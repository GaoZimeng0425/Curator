import AppKit
import SwiftUI

// MARK: - 三栏 Wiki（主界面唯一形态）

//
// 侧栏（目录树/星标/待整理/标签 + 来源目录 B 站 / Dia） | 条目列表 | Markdown 预览（可编辑）
// 外部存储变更（agent 归位）通过 2s 轮询 + 窗口激活刷新拉齐。
// 原生反馈面（2026-11-12）：底部状态栏与 toast 退役——计数进窗口副标题（Mail 式），
// 快捷键进菜单栏（CuratorApp.commands）；收录成功靠「待整理」角标 +1 /
// 已在库直接选中，失败走系统 alert。

extension Notification.Name {
    /// 菜单栏「搜索 ⌘F」→ 工具栏搜索框（ToolbarSearchField）自己聚焦
    static let curatorFocusSearch = Notification.Name("curatorFocusSearch")
    /// 卡片右键「编辑」→ 详情进编辑态（object = 条目 id；卡片先选中再发）
    static let curatorBeginEdit = Notification.Name("curatorBeginEdit")
}

struct WikiSceneView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(SourceBrowser.self) private var browser
    @Environment(WikiCaptureService.self) private var captureService
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(MainWindowPresenter.self) private var mainWindowPresenter
    @Environment(GitHubSyncCenter.self) private var syncCenter
    @Environment(ToastCenter.self) private var toastCenter
    @Environment(\.linkOpener) private var linkOpener
    @AppStorage("design.density") private var densityRaw = Design.Density.regular.rawValue
    @AppStorage("wiki.layout") private var layoutRaw = WikiLayout.list.rawValue
    /// 网格当前列数（网格量出，键盘 ↑↓ 按它跨行）
    @State private var gridColumns = 1
    /// 网格模式的详情浮层
    @State private var detailPanelShown = false
    /// 网格模式的详情编辑状态（编辑按钮在网格工具栏、表单在详情浮层里）
    @State private var detailEditing = false
    /// 看大图：封面和正文图点开都走它，盖住整个窗口
    @State private var imageViewer = ImageViewerCenter()

    /// 拖拽收录失败等场景的系统弹窗（原 toast 的错误分支收编于此）
    @State private var captureErrorText: String?

    private var density: Design.Density {
        Design.Density.resolve(densityRaw)
    }

    var body: some View {
        mainSplit
            .environment(\.designDensity, density)
            .environment(imageViewer)
    }

    private var layout: WikiLayout {
        WikiLayout(rawValue: layoutRaw) ?? .list
    }

    private var sourceSection: SourceSection? {
        if case let .source(section) = library.scope {
            section
        } else {
            nil
        }
    }

    /// 列表：三栏（侧栏 | 列表 | 详情）；网格：两栏（侧栏 | 全宽网格），详情浮在网格右侧。
    /// 来源目录（侧栏「B 站」「Dia」）= 网格样式（2026-11-29 用户：「新的两个目录, 应该是 gird 样式, 不是单独的两列加
    /// 固定详情的三栏布局」）：两栏（侧栏 | 全宽网格），详情浮在网格右侧，与库的网格布局同一个骨架；
    /// 网格布局下在库范围与来源目录之间切换，窗口骨架与侧栏是同一个 NavigationSplitView、不重建。
    @ViewBuilder
    private var split: some View {
        if library.scope == .wiki {
            // Wiki（2026-12-01）：不论列表 / 网格，都是三栏——中栏列页、右栏读页
            NavigationSplitView {
                WikiSidebarView()
            } content: {
                WikiPageListView()
            } detail: {
                WikiPageDetailView()
            }
        } else if library.scope == .graph || sourceSection != nil || layout == .grid {
            NavigationSplitView {
                WikiSidebarView()
            } detail: {
                if library.scope == .graph {
                    WikiGraphView()
                } else if let sourceSection {
                    sourceGrid(section: sourceSection)
                } else {
                    libraryGrid
                }
            }
        } else {
            NavigationSplitView {
                WikiSidebarView()
            } content: {
                WikiListView()
            } detail: {
                WikiDetailView()
            }
        }
    }

    /// 库的网格布局：详情浮在网格右侧（不用系统检查器：检查器展开会挤窄网格、卡片整体重排）。
    /// 浮层是「选中那一条」的详情：没有选中项（空范围、删掉了选中的那条）就不出。此前这时浮层照出，里面显示的是
    /// 三栏列表布局的那句「选择一条藏品 / 从中间列表选一条」（2026-11-29 用户：「星标目录里空白的样式不对」）
    private var libraryGrid: some View {
        WikiGridView(columns: $gridColumns, detailPanelShown: $detailPanelShown, isEditing: $detailEditing)
            .overlay(alignment: .trailing) {
                if detailPanelVisible {
                    WikiDetailView()
                        .environment(\.showsCaptureButton, false)
                        .environment(\.detailEditing, $detailEditing)
                        .environment(\.detailInFloatingPanel, true)
                        .modifier(FloatingDetailPanel())
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(Design.Motion.detailPanel, value: detailPanelVisible)
            .onAppear { detailPanelShown = library.selectedID != nil }
    }

    /// 浮层此刻是否在屏上：开关打开，且确有选中项。开关本身不清——换回有内容的范围时浮层原样回来
    private var detailPanelVisible: Bool {
        detailPanelShown && library.selectedID != nil
    }

    /// 来源目录的网格区：详情浮层跟着 SourceBrowser.selectedItem 走（点卡片即展开、点空白或 Esc 收起）
    private func sourceGrid(section: SourceSection) -> some View {
        SourceBrowserView(section: section)
            .overlay(alignment: .trailing) {
                if let item = browser.selectedItem {
                    SourceItemDetailView(item: item)
                        .id(item.id)
                        .modifier(FloatingDetailPanel())
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(Design.Motion.detailPanel, value: browser.selectedItem?.id)
    }

    private var mainSplit: some View {
        split
            // 窗口标题仍是当前范围（Mission Control / 窗口菜单用），但两种模式都不在工具栏里显示：
            // 列表模式中栏、网格模式网格段各自挂自绘范围名（ScopeTitleLabel，配方见 TagScopeMenu.swift）。
            // 网格模式 2026-11-26 也藏掉——系统标题自带的弹性空隙会把 [列表/网格] 挤到右边
            .navigationTitle(library.scope.title)
            .modifier(HideWindowToolbarTitle(hidden: true))
            // 不挂副标题：系统把标题与副标题挤成紧贴的两行（用户评「没有任何间距」），
            // 且每个范围的条数侧栏角标已给出，副标题是重复信息
            // 搜索框改自绘（ToolbarSearchField，2026-11-26 用户裁决）：列表模式挂在详情段、网格模式挂在网格工具栏，
            // 都排在工具簇最右；⌘F 由搜索框自己监听 curatorFocusSearch 聚焦
            .onDrop(of: [.url, .image], isTargeted: nil) { providers in
                handleDrop(providers)
            }
            .background(SceneKeyboardShortcuts(
                detailPanelShown: $detailPanelShown,
                layout: layout,
                gridColumns: gridColumns
            ))
            .background(MainWindowReporter())
            .modifier(BodyReplacementDialog())
            .alert(
                "收录失败",
                isPresented: Binding(
                    get: { captureErrorText != nil },
                    set: {
                        if !$0 {
                            captureErrorText = nil
                        }
                    }
                )
            ) {
                Button("好", role: .cancel) {}
            } message: {
                Text(captureErrorText ?? "")
            }
            .task {
                // 首帧后再注入全量数据：避免 NSTableView 在初始布局期被重入更新。
                // 只读这一次盘：此后一切改动（界面 / MCP / 扩展收录）都经应用内 WikiLibrary，
                // 内存即事实——不轮询、不监听文件（2026-11-14 用户裁决：资料库只经应用修改）
                try? await Task.sleep(for: .milliseconds(150))
                // GitHub 同步（规范 §4.5）：第一次读盘之前先同步，最多等 30 秒；超时或失败照常读盘
                await syncCenter.syncAtLaunch()
                library.refresh()
                // 正文 WebView 预热：首次点选条目时不再现场起 web 进程（实测首点 ~80ms）
                MarkdownWebViewPool.shared.prewarm()
            }
            .accessibilityIdentifier("wiki-scene")
    }

    /// 拖拽投放（URL 优先、图片次之）：等网络时提示条转圈；成功静默（待整理角标 +1 / 已在库选中），
    /// 失败走系统 alert。
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard WikiDropSupport.accepts(providers: providers) else { return false }
        Task {
            guard let payload = await WikiDropSupport.loadPayload(from: providers) else {
                captureErrorText = "无法识别拖入的内容"
                return
            }
            do {
                let outcome = try await toastCenter.whileLoading("正在收录…") {
                    try await captureService.submit(payload)
                }
                switch outcome {
                case .created:
                    break // 「待整理」计数 +1 即反馈
                case let .existing(item):
                    reveal(item)
                }
            } catch {
                captureErrorText = "收录失败：\(error.localizedDescription)"
            }
        }
        return true
    }

    /// 已在库：直接选中该条；若被当前筛选挡住，先回到「全部」。
    private func reveal(_ item: WikiItem) {
        library.scope = .all
        if !library.filtered.contains(where: { $0.id == item.id }) {
            library.query = ""
        }
        library.selectedID = item.id
    }
}

// MARK: - 主窗口弱引用（热键置前用；不再按窗口标题查找）

private struct MainWindowReporter: NSViewRepresentable {
    @Environment(MainWindowPresenter.self) private var presenter

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        Task { @MainActor in
            presenter.mainWindow = view.window
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        presenter.mainWindow = view.window
    }
}

// MARK: - 场景级快捷键（↑↓ / ↩；⌘F、⌘⇧C 已入菜单栏）

/// ↑↓ 走 NSEvent 本地 monitor（D1a：不占焦点，鼠标点击不被吞）；
/// 文本框编辑中一律放行，保证光标移动/回车换行照常。
private struct SceneKeyboardShortcuts: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(SourceBrowser.self) private var browser
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(ImageViewerCenter.self) private var imageViewer
    @Environment(\.linkOpener) private var linkOpener
    /// 网格模式的详情浮层：Esc 收起
    @Binding var detailPanelShown: Bool
    let layout: WikiLayout
    let gridColumns: Int
    @State private var monitor: Any?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear { installKeyMonitor() }
            .onDisappear { removeKeyMonitor() }
            // 监听闭包按值捕获 layout / 列数：变了就重装，免得按旧列数跨行
            .onChange(of: layout) { reinstallKeyMonitor() }
            .onChange(of: gridColumns) { reinstallKeyMonitor() }
    }

    private func installKeyMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // 大图开着时键盘先归它：Esc 只关大图，底下的详情浮层还开着
            if imageViewer.handleKeyDown(event) {
                return nil
            }
            let hasModifiers = !event.modifierFlags.isDisjoint(with: .deviceIndependentFlagsMask)
            guard !quickCapture.isPresented, !isTextEditing, !isNativeListFocused, !hasModifiers
            else { return event }
            // 来源目录（网格样式）：Esc 退出多选 / 收起详情浮层；↩ 打开选中那一条的原链接。
            // 有 sheet / 弹窗挂着时一律放行——那时的 Esc 与回车是它们的
            if case .source = library.scope, !hasModalAttached {
                switch event.charactersIgnoringModifiers {
                case "\u{1B}":
                    if browser.isSelecting {
                        browser.isSelecting = false
                        return nil
                    }
                    if browser.selectedItem != nil {
                        browser.select(nil)
                        return nil
                    }
                    return event
                case "\r":
                    if let url = browser.selectedItem.flatMap({ URL(string: $0.url) }) {
                        linkOpener.open(url)
                        return nil
                    }
                    return event
                default:
                    return event
                }
            }
            // 网格：←→ 逐张、↑↓ 跨一行；列表：↑↓ 逐条、←→ 放行
            let rowStep = layout == .grid ? max(gridColumns, 1) : 1
            switch event.charactersIgnoringModifiers {
            case "\u{F700}": // ↑
                library.moveSelection(by: -rowStep)
                return nil
            case "\u{F701}": // ↓
                library.moveSelection(by: rowStep)
                return nil
            case "\u{F702}" where layout == .grid: // ←
                library.moveSelection(by: -1)
                return nil
            case "\u{F703}" where layout == .grid: // →
                library.moveSelection(by: 1)
                return nil
            case "\u{1B}" where layout == .grid && detailPanelShown: // Esc
                detailPanelShown = false
                return nil
            case "\r": // ↩
                guard let url = library.selection?.url.flatMap(URL.init(string:)) else { return event }
                linkOpener.open(url)
                return nil
            default:
                return event
            }
        }
    }

    private func reinstallKeyMonitor() {
        removeKeyMonitor()
        installKeyMonitor()
    }

    private func removeKeyMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// 此刻有没有模态挂在那儿（sheet / 系统弹窗）
    private var hasModalAttached: Bool {
        NSApp.modalWindow != nil || NSApp.windows.contains { $0.attachedSheet != nil }
    }

    /// 当前键盘焦点是否落在可编辑文本上：放行方向键与回车，避免抢走编辑操作。
    private var isTextEditing: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    /// 焦点在系统 List（NSTableView / NSOutlineView）上时放行 ↑↓↩，交给它自己导航。
    /// 只算侧栏那张：中栏的表没绑 selection（选中由 library.selectedID 管、↑↓ 归这里处理），
    /// 右键菜单收起后它也会成为第一响应者，那时不能把 ↑↓ 让出去。
    private var isNativeListFocused: Bool {
        guard let table = NSApp.keyWindow?.firstResponder as? NSTableView else { return false }
        return table !== MiddleListTable.table
    }
}

// MARK: - 隐藏工具栏里的窗口标题（范围名由各栏自绘的 ScopeTitleLabel 承担）

private struct HideWindowToolbarTitle: ViewModifier {
    let hidden: Bool

    func body(content: Content) -> some View {
        if hidden {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

// MARK: - 网格的详情浮层（系统材质圆角面板，盖在网格右侧；网格列数与宽度不变。库的网格布局与来源目录共用）

struct FloatingDetailPanel: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Design.Radius.detailPanel, style: .continuous)
        content
            .frame(width: Design.Metrics.detailPanelWidth)
            .frame(maxHeight: .infinity)
            .background(.regularMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth))
            .shadow(
                color: Design.Palette.floatingShadow,
                radius: Design.Metrics.detailPanelShadowRadius,
                y: Design.Metrics.detailPanelShadowY
            )
            .padding(Design.Metrics.detailPanelInset)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wiki-detail-panel")
    }
}
