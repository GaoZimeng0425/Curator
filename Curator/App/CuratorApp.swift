import AppKit
import SwiftUI

// MARK: - 主窗口呈现协调（热键必须把 Curator 带到前台）

/// 组合根 init 里拿不到 SwiftUI openWindow 环境——主场景 onAppear 注册动作，
/// 热键侧经这里调用：激活应用 → 已有主窗口就置前，没有（被关掉）就重开。
@Observable
@MainActor
final class MainWindowPresenter {
    /// 主场景注册的重开动作（openWindow(id: "main")）。
    var reopenMain: (() -> Void)?
    /// 主窗口弱引用（场景侧 MainWindowReporter 写入）——不再按标题查找。
    weak var mainWindow: NSWindow?

    /// 前置主窗口：activate → 有窗口就置前，没有（被关掉）就重开。
    /// activate/窗口查找注入位：单测断言「激活先于置前/重开」的顺序与分支。
    func bringAppForward(
        activate: () -> Void = { NSApp.activate(ignoringOtherApps: true) },
        findMainWindow: (() -> NSWindow?)? = nil
    ) {
        activate()
        if let window = findMainWindow?() ?? mainWindow {
            window.makeKeyAndOrderFront(nil)
        } else {
            reopenMain?()
        }
    }
}

@main
struct CuratorApp: App {
    // Wiki 三件套：运行时资料库 / 收录编排 / 全局热键
    @State private var library: WikiLibrary
    @State private var captureService: WikiCaptureService
    @State private var hotkeyCenter: GlobalHotkeyCenter
    /// u7 配对凭据：pair.json 的生成/重置（扩展走 /health 校验配对码）。
    @State private var pairTokenStore: PairTokenStore
    /// 通道（u3）：回环 HTTP 服务，/capture 转接收录编排；degraded 不阻断主应用。
    @State private var captureServer: CaptureServer
    /// ⌘⇧C：剪贴板 URL 直接收下；否则最小浮层（QuickCaptureCenter）。
    @State private var quickCapture = QuickCaptureCenter()
    @State private var mainWindowPresenter = MainWindowPresenter()

    init() {
        // MCP 通道优先：`Curator --mcp` = 纯 stdio MCP server，主线程不建 UI/不注册热键/不占端口
        if CommandLine.arguments.contains("--mcp") {
            WikiMCPServer.runAndExit()
        }
        let library = WikiLibrary()
        _library = State(initialValue: library)
        let fetcher = MetadataFetcher()
        let capture = WikiCaptureService(library: library, fetcher: fetcher)
        _captureService = State(initialValue: capture)
        let presenter = MainWindowPresenter()
        _mainWindowPresenter = State(initialValue: presenter)
        let quickCapture = QuickCaptureCenter()
        _quickCapture = State(initialValue: quickCapture)
        // 热键全同步（NFR2.1）：先 bringAppForward（activate + 主窗口置前/重开），
        // 再开快捷收录浮层（剪贴板预填在 requestBegin 内，与工具栏＋行为一致）
        _hotkeyCenter = State(initialValue: GlobalHotkeyCenter(
            onTrigger: Self.makeHotkeyTrigger(presenter: presenter, quickCapture: quickCapture)
        ))
        let pairStore = PairTokenStore()
        _pairTokenStore = State(initialValue: pairStore)
        let server = CaptureServer(
            submitter: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .extension),
            directoryStore: ChannelDirectoryStore(),
            pairTokenStore: pairStore
        )
        _captureServer = State(initialValue: server)
        // 退出即失效（BR3.4）：willTerminate 在主线程派发，assumeIsolated 是断言不是赌注
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak captureServer] _ in
            MainActor.assumeIsolated {
                captureServer?.stop()
            }
        }
    }

    var body: some Scene {
        WindowGroup("Curator", id: "main") {
            WikiSceneView()
                .environment(library)
                .environment(captureService)
                .environment(quickCapture)
                .environment(mainWindowPresenter)
                .frame(minWidth: 1080, minHeight: 640)
                .task {
                    hotkeyCenter.start()
                    startCaptureChannelIfNeeded()
                    handleLaunchArguments()
                    // 原生质感：窗口不再强制不透明——侧栏材质透桌面，随系统浅/深切换
                }
        }
        .defaultSize(width: 1280, height: 760)
        .commands {
            // 文件菜单：收录…（快捷键从工具栏按钮迁到菜单栏；工具栏按钮保留）
            CommandGroup(after: .newItem) {
                Button("收录链接…") {
                    mainWindowPresenter.bringAppForward()
                    quickCapture.requestBegin()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            // 编辑菜单：搜索（场景层监听 curatorFocusSearch 聚焦搜索框）
            CommandGroup(after: .textEditing) {
                Divider()
                Button("搜索") {
                    NotificationCenter.default.post(name: .curatorFocusSearch, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            // 条目菜单：对当前选中条目的动作（原底部状态栏键帽提示的正式归宿）
            CommandMenu("条目") {
                Button("打开原链接") {
                    if let url = library.selection?.url.flatMap(URL.init(string:)) {
                        NSWorkspace.shared.open(url)
                    }
                }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(library.selection?.url == nil)

                Button("拷贝链接") {
                    if let url = library.selection?.url.flatMap(URL.init(string:)) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url.absoluteString, forType: .string)
                    }
                }
                .disabled(library.selection?.url == nil)

                Divider()

                Button(library.selection?.starred == true ? "取消星标" : "星标") {
                    if let item = library.selection {
                        _ = try? library.toggleStar(id: item.id)
                    }
                }
                .disabled(library.selection == nil)
            }
        }
        Settings {
            SettingsView()
                .environment(library)
                .environment(hotkeyCenter)
        }
    }

    // MARK: 热键回调（先激活再收录）

    /// 热键触发序列：bringAppForward → 开最小收录浮层（剪贴板链接预填，可改可取消）。
    /// 拆静态工厂让「activate 一定先于开浮层」可测。
    static func makeHotkeyTrigger(
        presenter: MainWindowPresenter,
        quickCapture: QuickCaptureCenter
    ) -> () -> Void {
        {
            presenter.bringAppForward()
            quickCapture.requestBegin()
        }
    }

    // MARK: 通道生命周期（u3 / BR3.4）

    /// 首帧后起通道：degraded 不阻断启动（NFR5.2）——通道关闭只影响分享菜单
    /// 入口（扩展侧呈现 appNotRunning），浮层/拖拽的进程内直调照常。
    /// 测试宿主不占端口（与历史口径一致）。
    private func startCaptureChannelIfNeeded() {
        guard !isTestLaunch else { return }
        if case .degraded = captureServer.start() {
            // 通道降级已是终态：留痕在 CaptureServer 内完成，这里不重试不阻断
        }
    }

    /// 测试/冒烟启动判定：XCTest 单元宿主带 XCTestConfigurationFilePath；
    /// UI audit 用例全部经 --curator-* 启动参数拉起宿主。
    private var isTestLaunch: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || CommandLine.arguments.contains { $0.hasPrefix("--curator-") }
    }

    /// 启动自检参数：--curator-dump-stats 打印统计；--curator-autoquit 随后退出；
    /// --curator-open-capture 开快捷收录浮层（冒烟用）。
    private func handleLaunchArguments() {
        let arguments = CommandLine.arguments
        if arguments.contains("--curator-dump-stats") {
            library.refresh() // 统计要如实反映文件树；不走首帧延迟
            print(libraryStatsDescription)
        }
        if arguments.contains("--curator-export-wiki") {
            // P1 一次性导出：SwiftData → 文件树（落 _inbox/）。仅在显式传参时执行；
            // 故意不拦 isTestLaunch——任何 --curator-* 都判定为测试启动，拦了自己就跑不了。
            runWikiExport(arguments: arguments)
        }
        if arguments.contains("--curator-open-capture") {
            quickCapture.requestBegin()
        }
        if arguments.contains("--curator-autoquit") {
            Task {
                try? await Task.sleep(for: .seconds(2))
                exit(0)
            }
        }
    }

    /// P1 一次性导出：`--curator-export-wiki`，可选 `--curator-wiki-root=/path`（默认 ~/Curator）。
    /// 只读源库、只写文件树；跑完不留进程（导出工具不是常驻功能）。
    private func runWikiExport(arguments: [String]) {
        let root: URL = if let flag = arguments.first(where: { $0.hasPrefix("--curator-wiki-root=") }) {
            URL(fileURLWithPath: String(flag.dropFirst("--curator-wiki-root=".count)))
        } else {
            FileManager.default.homeDirectoryForCurrentUser
                .appending(path: "Curator", directoryHint: .isDirectory)
        }
        do {
            // 惰性打开 SwiftData——正常启动路径不再碰旧库
            let legacyStore = ItemStore(inMemory: false)
            let report = try WikiExporter.run(root: root, itemStore: legacyStore, imageStore: ImageStore())
            print("Curator 导出完成 → \(root.path)\n\(report.summary)")
        } catch {
            print("Curator 导出失败: \(error)")
        }
        exit(0)
    }

    /// 自检统计：条目 / 待整理 / 星标 / 按类型计数（读内存索引，无副作用）。
    private var libraryStatsDescription: String {
        var lines = ["条目 \(library.totalCount) 条 / 待整理 \(library.inboxCount) / 星标 \(library.starredCount)"]
        for type in ItemType.allCases {
            let count = library.items.filter { $0.type == type }.count
            lines.append("\(type.title):\(count)")
        }
        return lines.joined(separator: "\n")
    }
}
