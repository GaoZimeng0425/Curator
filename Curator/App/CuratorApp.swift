import AppKit
import OSLog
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
    /// 通道（u3）：回环 HTTP 服务，/capture 转接收录编排；degraded 不阻断主应用。
    @State private var captureServer: CaptureServer
    /// 远程访问面：私网监听 + token 准入（261122-android-viewer）；设置页控制启停。
    @State private var remoteReadServer: RemoteReadServer
    /// ⌘⇧C：剪贴板 URL 直接收下；否则最小浮层（QuickCaptureCenter）。
    @State private var quickCapture = QuickCaptureCenter()
    @State private var mainWindowPresenter = MainWindowPresenter()
    /// 收录结果 toast（独立玻璃浮窗：收录即收面板后由它报成功/失败）
    @State private var toastCenter = ToastCenter()
    /// 快捷收录玻璃面板（不依附主窗口；跟随 quickCapture.isPresented 呈现 / 收起）
    @State private var capturePanel: QuickCapturePanelController
    /// toast 玻璃浮窗（跟随 toastCenter.current 呈现 / 收起）
    @State private var toastPanel: ToastPanelController
    /// 来源目录（侧栏「B 站」「Dia」：浏览 + 多选收藏 → 待整理）：来源浏览器与登录页共用
    @State private var sourceBrowser: SourceBrowser
    /// GitHub 同步（规范 §4.5）：设置 / 状态 / 调度；同步本身在 LibrarySyncEngine（actor）里跑
    @State private var syncCenter: GitHubSyncCenter

    init() {
        // MCP 转发端优先：`Curator --mcp` = stdio 转发进程，把请求交给运行中的应用处理；
        // 主线程不建 UI/不注册热键/不占端口
        if CommandLine.arguments.contains("--mcp") {
            WikiMCPServer.runAndExit()
        }
        let library = WikiLibrary()
        _library = State(initialValue: library)
        let fetcher = MetadataFetcher()
        // 面板/热键走的收录编排带正文提取（离屏 WKWebView，同一引擎与扩展共享）；
        // HTTP 通道与 MCP 实例不注入——通道有 5s 预算、扩展自带正文，MCP create 自带 body
        let capture = WikiCaptureService(library: library, fetcher: fetcher, articleExtractor: WebArticleExtractor())
        _captureService = State(initialValue: capture)
        let presenter = MainWindowPresenter()
        _mainWindowPresenter = State(initialValue: presenter)
        let quickCapture = QuickCaptureCenter()
        _quickCapture = State(initialValue: quickCapture)
        let toastCenter = ToastCenter()
        _toastCenter = State(initialValue: toastCenter)
        _capturePanel = State(initialValue: QuickCapturePanelController(quickCapture: quickCapture) {
            AnyView(
                WikiQuickCaptureView()
                    .environment(library)
                    .environment(capture)
                    .environment(quickCapture)
                    .environment(toastCenter)
                    .environment(presenter)
            )
        })
        _toastPanel = State(initialValue: ToastPanelController(toast: toastCenter) {
            AnyView(
                WikiToastView()
                    .environment(toastCenter)
            )
        })
        // 来源目录的收藏走独立的收录编排：来源记账用 .sync；只收元数据，正文留给「重新收集」。
        // 「同步」只保存来源的列表（不收东西）；手机端经远程读面读的就是这份保存的列表
        let sourceBrowser = SourceBrowser(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .sync)
        )
        _sourceBrowser = State(initialValue: sourceBrowser)
        // GitHub 同步：资料库每次写完起倒计时；拉到远端改动就重新读盘；换了资料库目录就按新目录重看关联状态。
        // 测试宿主与 --curator-* 启动不探测环境、不起定时器（同热键 / 端口的口径）
        let syncCenter = GitHubSyncCenter(rootProvider: { library.root }, toolchain: LocalSyncToolchain())
        _syncCenter = State(initialValue: syncCenter)
        Self.connectSync(syncCenter, library: library, sourceBrowser: sourceBrowser)
        // 热键全同步（NFR2.1）：直接开快捷收录面板（剪贴板预填在 requestBegin 内）；
        // 面板浮在当前应用之上，不再把主窗口拽到前台
        let hotkeyCenter = GlobalHotkeyCenter(onTrigger: Self.makeHotkeyTrigger(quickCapture: quickCapture))
        _hotkeyCenter = State(initialValue: hotkeyCenter)
        let server = CaptureServer(
            submitter: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .extension),
            // 主端点落应用自有目录（MCP 转发端读这里）；App Group 只作分享扩展的尽力镜像
            directoryStore: ChannelDirectoryStore(baseURL: ChannelDirectoryStore.localBaseURL()),
            mirrorStores: [ChannelDirectoryStore()]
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
        // 远程访问面（261122-android-viewer 起，261122-android-share-capture 扩两写路由）：
        // 独立于回环收录通道，只监听 Tailscale、飞连、局域网的地址；默认关——仅在设置里开过后随启动自动
        // 拉起（FR1.1 绑定面可开关）。写面 capture 走共享收录管线——submitter 与回环
        // 通道同款编排，仅来源记账用 `.share`（分享菜单，既有四值枚举内）。
        // 没连上可用的网不阻断启动，原因由设置页呈现；测试宿主不占端口
        let remoteReadServer = RemoteReadServer(
            library: library,
            tokenStore: RemoteReadTokenStore(),
            submitter: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .share),
            sourceSnapshots: { sourceBrowser.savedSnapshot(for: $0) },
            sourceStates: { sourceBrowser.remoteSyncState(for: $0) }
        )
        _remoteReadServer = State(initialValue: remoteReadServer)
        if !Self.isTestLaunch, UserDefaults.standard.bool(forKey: "remoteRead.enabled") {
            remoteReadServer.start()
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
        ) { [weak captureServer, weak remoteReadServer, weak syncCenter] _ in
            MainActor.assumeIsolated {
                captureServer?.stop()
                remoteReadServer?.stop()
                // 退出前把没推的改动尽量推掉（规范 §4.5：最多等 10 秒）
                syncCenter?.syncBeforeQuit()
            }
        }
    }

    var body: some Scene {
        WindowGroup("Curator", id: "main") {
            WikiSceneView()
                .environment(library)
                .environment(captureService)
                .environment(quickCapture)
                .environment(toastCenter)
                .environment(mainWindowPresenter)
                .environment(sourceBrowser)
                .environment(syncCenter)
                // 不要在根视图上设全局 tint（2026-11-29 试过用 `.tint(Design.Palette.accent)` 去掉系统控件的蓝色，当晚撤回）：
                // tint 会把所有 `.glass` 玻璃按钮染成琥珀实心——用户：「为什么这个按钮又被改成黄色了, 我都说了多少次了,
                // 主题色不是黄色」。强调色只表示选中与星标，不铺按钮。系统控件的蓝色只在点到的那一处单独处理：
                // 侧栏「待整理」计数与图标显式用 `Palette.accent`，工具栏「列表 / 网格」分段（LayoutModePicker）自己带 tint。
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

                // 没正文的条目：就地补正文（2026-11-27 用户追加「重新收集」）
                if let item = library.selection {
                    RecollectAction.menuItem(for: item, capture: captureService, toast: toastCenter)
                }
            }
        }
        Settings {
            SettingsView()
                .environment(library)
                .environment(hotkeyCenter)
                .environment(remoteReadServer)
                .environment(syncCenter)
        }
    }

    // MARK: 热键回调

    /// 热键触发：先读前台浏览器当前页（必须在自家面板上屏前拿 frontmost；
    /// AX 主路 + AppleScript 兜底），读到就预填 URL+标题，否则回落剪贴板预填。
    /// 面板是非激活浮层，不再先 bringAppForward——收录不打断当前应用（2026-11-16 用户裁决）。
    /// frontmostReader 注入位：单测注入 { nil } 钉死剪贴板路径——真机前台浏览器
    /// 依赖授权与环境，进测试只会产出环境红（2026-11-22 实录）。
    static func makeHotkeyTrigger(
        quickCapture: QuickCaptureCenter,
        frontmostReader: @escaping () -> FrontmostPage? = { FrontmostSource.read() }
    ) -> () -> Void {
        {
            let page = frontmostReader()
            quickCapture.requestBegin(
                seed: page?.url?.absoluteString,
                title: page?.pageTitle
            )
        }
    }

    // MARK: GitHub 同步接线

    private static func connectSync(_ syncCenter: GitHubSyncCenter, library: WikiLibrary, sourceBrowser: SourceBrowser) {
        library.onWrite = { [weak syncCenter] in syncCenter?.noteLocalWrite() }
        library.onRootChange = { [weak syncCenter, weak sourceBrowser] in
            syncCenter?.rootDidChange()
            sourceBrowser?.reloadSavedLists()
        }
        syncCenter.onRemoteChanges = { [weak library, weak sourceBrowser] in
            library?.refresh()
            sourceBrowser?.reloadSavedLists()
        }
        if !isTestLaunch {
            adoptLegacySourceLists(into: sourceBrowser.store)
            syncCenter.start()
        }
    }

    /// 2026-12-24 之前来源列表存在 App Support：启动时搬进资料库，好随资料库同步。
    /// 没搬成不挡启动，旧文件还在，下次启动再试
    private static func adoptLegacySourceLists(into store: SourceSnapshotStore) {
        do {
            try store.adoptLegacyLists()
        } catch {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Curator", category: "sources")
                .error("来源列表没搬进资料库：\(error.localizedDescription, privacy: .public)")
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
