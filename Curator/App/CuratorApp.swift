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
    /// 快捷收录玻璃面板（不依附主窗口；跟随 quickCapture.isPresented 呈现 / 收起）
    @State private var capturePanel: QuickCapturePanelController

    init() {
        // MCP 转发端优先：`Curator --mcp` = stdio 转发进程，把请求交给运行中的应用处理；
        // 主线程不建 UI/不注册热键/不占端口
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
        _capturePanel = State(initialValue: QuickCapturePanelController(quickCapture: quickCapture) {
            AnyView(
                WikiQuickCaptureView()
                    .environment(library)
                    .environment(capture)
                    .environment(quickCapture)
                    .environment(presenter)
            )
        })
        // 热键全同步（NFR2.1）：直接开快捷收录面板（剪贴板预填在 requestBegin 内）；
        // 面板浮在当前应用之上，不再把主窗口拽到前台
        let hotkeyCenter = GlobalHotkeyCenter(onTrigger: Self.makeHotkeyTrigger(quickCapture: quickCapture))
        _hotkeyCenter = State(initialValue: hotkeyCenter)
        let pairStore = PairTokenStore()
        _pairTokenStore = State(initialValue: pairStore)
        let server = CaptureServer(
            submitter: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .extension),
            // 主端点落应用自有目录（MCP 转发端读这里）；App Group 只作分享扩展的尽力镜像
            directoryStore: ChannelDirectoryStore(baseURL: ChannelDirectoryStore.localBaseURL()),
            mirrorStores: [ChannelDirectoryStore()],
            pairTokenStore: pairStore
        )
        // MCP 挂在同一条本地通道上，与界面共用这个 library（`Curator --mcp` 只做转发）
        let mcpServer = WikiMCPServer(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .manual)
        )
        server.mcpHandler = { line in
            // 无窗口启动时资料库还没读过盘（首读挂在窗口首帧后）：首个 MCP 请求补读一次
            if !library.hasLoaded {
                library.refresh()
            }
            return await mcpServer.handleLine(line)
        }
        _captureServer = State(initialValue: server)
        // 通道随应用启动，不等窗口：应用开着但没有窗口时（关窗 / 恢复为无窗口），
        // MCP 转发与扩展收录照样可用。degraded 不阻断启动（NFR5.2）；测试宿主不占端口
        if !Self.isTestLaunch {
            _ = server.start()
        }
        // 全局热键随应用就绪注册，不等窗口：无窗口时 ⌘⇧C 照样能唤起收录面板。
        // 测试宿主不注册，免得抢走正在运行的正式版的热键
        if !Self.isTestLaunch {
            NotificationCenter.default.addObserver(
                forName: NSApplication.didFinishLaunchingNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    _ = hotkeyCenter.start()
                }
            }
        }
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
                    handleLaunchArguments()
                    // 原生质感：窗口不再强制不透明——侧栏材质透桌面，随系统浅/深切换
                }
        }
        .defaultSize(width: 1280, height: 760)
        .commands {
            // 文件菜单：收录…（快捷键从工具栏按钮迁到菜单栏；工具栏按钮保留）
            CommandGroup(after: .newItem) {
                Button("收录链接…") {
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

    // MARK: 热键回调

    /// 热键触发：开快捷收录面板（剪贴板链接预填，可改可取消）。面板是非激活浮层，
    /// 不再先 bringAppForward——收录不打断当前应用（2026-11-16 用户裁决）。
    static func makeHotkeyTrigger(quickCapture: QuickCaptureCenter) -> () -> Void {
        {
            quickCapture.requestBegin()
        }
    }

    // MARK: 启动判定

    /// 测试/冒烟启动判定：XCTest 单元宿主带 XCTestConfigurationFilePath；
    /// UI audit 用例全部经 --curator-* 启动参数拉起宿主。
    /// static：init 里起通道时 self 尚未初始化完，只能用类型级判定。
    private static var isTestLaunch: Bool {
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
