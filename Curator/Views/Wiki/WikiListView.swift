import AppKit
import SwiftUI

// MARK: - 条目列表（三栏 Wiki 中栏 · 卡片 + 吸顶日期分节）

//
// 2026-11-14 原生化：用户指定保留卡片式与吸顶日期分节，故不换系统 List（其选中底色会画在
// 卡片背后、吸顶分节也不可控），继续 ScrollView + LazyVStack，但去掉网页信号：
// 悬停不变色、卡片与字号收到系统尺度（标题 13pt）、脚行不用等宽字、搜索框无描边灰底。
// 右缘让出滚动条宽度（DESIGN.md「滚动条永远留位」）。
// 键盘 ↑↓ 仍走场景层 NSEvent monitor；这里只负责把选中项滚进可视区。

struct WikiListView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density
    @FocusState.Binding var searchFocused: Bool

    @State private var pendingDelete: WikiItem?
    @State private var showFailures = false
    @State private var deleteMonitor: Any?
    /// 鼠标点选置位：跳过一次「滚进可视区」（那是给键盘 ↑↓ 用的）
    @State private var suppressNextScroll = false
    /// 已滚到分节栏下的分节（驱动栏里显示哪一组）
    @State private var crossedBands: Set<WikiQuery.TimeBand> = []
    /// 滚动区顶部内缩（工具栏 + 分节栏）：分节标题越过它即视为进入栏下
    @State private var scrollTopInset: CGFloat = 0

    var body: some View {
        // 标题第二行（当前所在时间分节）：每次 body 只算一次，与行内分节标题的越线判断同源
        let bandTitle = currentBandTitle
        list
            .background(Design.Palette.panel)
            // 列分隔线交给 NavigationSplitView 系统分隔条，不再自画竖发丝线
            .onAppear { installDeleteMonitor() }
            .onDisappear { removeDeleteMonitor() }
            .confirmationDialog(
                pendingDelete.map { "删除《\($0.title)》？" } ?? "删除？",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: {
                        if !$0 {
                            pendingDelete = nil
                        }
                    }
                ),
                titleVisibility: .visible
            ) {
                if let item = pendingDelete {
                    Button("移到废纸篓", role: .destructive) {
                        try? library.delete(id: item.id)
                        pendingDelete = nil
                    }
                }
                Button("取消", role: .cancel) { pendingDelete = nil }
            } message: {
                Text("文件会移入系统废纸篓，可恢复。")
            }
            .alert("无法解析的文件", isPresented: $showFailures) {
                Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
                Button("好", role: .cancel) {}
            } message: {
                Text(failureDetail())
            }
            .navigationSplitViewColumnWidth(
                min: Design.Metrics.listMinWidth,
                ideal: Design.Metrics.listIdealWidth,
                max: Design.Metrics.listMaxWidth
            )
            // 中栏自己的工具栏段：左缘范围名 ＋ 右缘标签筛选（配方与实测落点见 TagScopeMenu.swift 头注）
            .toolbar {
                if #available(macOS 26.0, *) {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: bandTitle)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: bandTitle)
                    }
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                }
                if !library.allTagCounts.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        TagScopeMenu()
                    }
                }
            }
    }

    // MARK: 列表

    private func clearFilters() {
        library.query = ""
        library.scope = .all
    }

    private var list: some View {
        let items = library.filtered
        return Group {
            if !library.hasLoaded {
                ListSkeletonView()
            } else if items.isEmpty, library.totalCount == 0, !library.failures.isEmpty {
                errorState
            } else if items.isEmpty {
                emptyState
            } else {
                VStack(spacing: 0) {
                    if !library.failures.isEmpty {
                        errorBanner
                    }
                    rows(items)
                }
            }
        }
    }

    // 时间分节的呈现（2026-11-23 用户裁决）：「当前所在分节」名放在中栏标题的第二行（ScopeTitleLabel），
    // 不再占工具栏下方的一条 safeAreaBar——原先标题 / 分节栏 / 卡片三者左缘各不相同（7.5 / 16.5 / 20.5pt）。
    // 第一组的名字由标题承载、不画行内标题；后续各组的行内标题滚到工具栏下时，标题第二行换成该组名。
    // 工具栏的常亮底改由 SteadyToolbarBackdrop 负责（原先那条 safeAreaBar 顺带提供了它）。

    private func rows(_ items: [WikiItem]) -> some View {
        // 多组才分节（今天/昨天/过去 7 天/过去 30 天/按月/按年）；单组保持平铺
        let groups = WikiQuery.timeBands(items)
        let grouped = groups.count > 1
        // 顶 / 底留白：扣掉卡片行自带的半行距，首张卡到工具栏、末张卡到窗口底正好是 listEdgePadding
        let edgeSpacer = max(0, Design.Metrics.listEdgePadding - density.listRowSpacing / 2)
        // 系统 List（NSTableView）承载：滚出屏幕的行回收复用，滚动时不再逐卡重建
        // 按钮/手势/文字/追踪区（2026-11-15 正式版实测，追踪区重算是滚动卡顿第一项）。
        // 不绑 List 的 selection：选中仍由 library.selectedID 管、卡片自绘选中态，
        // List 因此不画系统选中底；↑↓ 本就由场景层监听处理。
        return ScrollViewReader { proxy in
            List {
                ListEdgeSpacer(height: edgeSpacer)
                if grouped {
                    ForEach(Array(groups.enumerated()), id: \.element.band) { index, group in
                        if index > 0 {
                            bandHeader(group.band, count: group.items.count)
                                .plainListRow(EdgeInsets())
                        }
                        ForEach(group.items) { item in
                            cardRow(item)
                        }
                    }
                } else {
                    ForEach(items) { item in
                        cardRow(item)
                    }
                }
                ListEdgeSpacer(height: edgeSpacer)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .modifier(SteadyToolbarBackdrop())
            // 关掉 SwiftUI 给「获得焦点的 List」画的焦点效果（键盘焦点进列表时的整表描边）。
            // 注意：右键卡片时那圈蓝框不是它画的，是表的「右键菜单目标行」高亮，见 MiddleListTableTuner。
            .focusEffectDisabled()
            .environment(\.defaultMinListRowHeight, 0)
            .background(MiddleListTableTuner())
            // 上下的留白走 ListEdgeSpacer 占位行，不用 .contentMargins(…, for: .scrollContent)：
            // 后者对 macOS 的 List 行位置不起作用（复刻探针实测：设 16 与设 0，首行都贴在工具栏下 2pt）
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, inset in
                scrollTopInset = inset
            }
            .onChange(of: groups.map(\.band)) {
                crossedBands = []
            }
            .onChange(of: library.selectedID) { _, newID in
                guard let newID else { return }
                // 滚进可视区只服务键盘 ↑↓ 选中的场景
                if suppressNextScroll {
                    suppressNextScroll = false
                } else {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
        .accessibilityIdentifier("wiki-item-list")
    }

    /// 行内分节标题；同时上报「是否已滚到分节栏下」——只在越线那一刻回调一次，
    /// 不随每帧滚动写状态（每帧写会让整列表重算）
    private func bandHeader(_ band: WikiQuery.TimeBand, count: Int) -> some View {
        let threshold = scrollTopInset
        // 左缘与卡片边缘齐（不是卡片内文字）：标题块、行内分节标题、卡片三者同一条左缘
        return ListSectionHeader(name: band.title, count: count, leadingInset: Design.Metrics.listCardLeading)
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .scrollView).minY <= threshold + 1
            } action: { crossed in
                if crossed {
                    crossedBands.insert(band)
                } else {
                    crossedBands.remove(band)
                }
            }
    }

    /// 标题第二行＝当前所在的时间分节：多组时是最后一个已滚到工具栏下的组（都没越线＝第一组），
    /// 单组就是那一组；没有条目为 nil
    private var currentBandTitle: String? {
        let groups = WikiQuery.timeBands(library.filtered)
        guard let first = groups.first else { return nil }
        var current = first
        if groups.count > 1, let crossed = groups.dropFirst().last(where: { crossedBands.contains($0.band) }) {
            current = crossed
        }
        return current.band.title
    }

    /// 卡片行：左右内边距在行内缩（右缘让出滚动条），卡间距拆成上下各半
    /// 卡片行：左右内边距在行内缩（数值与推导见 Design.Metrics.listCard*），卡间距拆成上下各半
    private func cardRow(_ item: WikiItem) -> some View {
        let half = density.listRowSpacing / 2
        return elementRow(item)
            .plainListRow(EdgeInsets(
                top: half,
                leading: Design.Metrics.listCardLeading,
                bottom: half,
                trailing: Design.Metrics.listCardTrailing
            ))
            .id(item.id)
    }

    /// 选中态由列表传入、行做 Equatable：点选只重算新旧两张卡，而不是屏上所有卡
    /// （旧实现每张卡各读 library.selectedID，一次点选全部重算，2026-11-14 实测）
    private func elementRow(_ item: WikiItem) -> some View {
        WikiElementRow(
            item: item,
            isSelected: library.selectedID == item.id,
            onOpen: { url in linkOpener.open(url) },
            onToggleStar: {
                _ = try? library.toggleStar(id: item.id)
            },
            onSelect: {
                // 鼠标点击：选中但不牵动滚动条（人已经看着它了）
                suppressNextScroll = true
                library.selectedID = item.id
            },
            onDelete: { pendingDelete = item }
        )
        .equatable()
    }
}

// MARK: - 列表分节标题（行内、随内容滚动；不自画底色；网格共用）

struct ListSectionHeader: View {
    let name: String
    let count: Int
    /// 文字左缘的额外内缩（叠加在容器自己的内缩之上）：列表取卡片边缘宽度，网格保持卡片内容宽度
    var leadingInset: CGFloat = Design.Spacing.md + Design.Spacing.xs

    var body: some View {
        Text(name)
            .font(Design.Font.listSectionHeader)
            .foregroundStyle(Design.Palette.ink)
            // 右缘让出滚动条（DESIGN.md「滚动条永远留位」）
            .padding(.leading, leadingInset)
            .padding(.trailing, Design.Metrics.scrollerGutter)
            .padding(.top, Design.Metrics.listSectionHeaderTopPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(name)，\(count) 条")
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 中栏系统 List 的 AppKit 侧句柄（键盘焦点登记 · 焦点框兜底）

/// List 在 macOS 上是一张 NSOutlineView（探针里看到的类名 SwiftUIOutlineListView）。
/// 它没绑 selection：一旦成为第一响应者，场景层的键盘监听会把 ↑↓ 让给它，原生导航却无事可做——
/// 所以把它登记在这里，`SceneKeyboardShortcuts` 据此不把它当作「获得焦点的原生 List」。
/// 顺带把表自己的焦点框也关掉（AppKit 侧兜底）。SwiftUI 的 `.focusable(false)` 会把列表的
/// 布局撑坏（探针里宿主视图高过窗口），别用。
///
/// 右键卡片时卡片背后那圈蓝框（2026-11-24 用户报，前两次按「焦点框」修都没打中）：根因是 NSTableView
/// 的「右键菜单目标」高亮——卡片的 `.contextMenu` 经表弹出，表把 clickedRow 设为该行，并用
/// `drawContextMenuHighlight(forRow:)` 沿整条行视图（全宽，含行内缩）描一圈蓝框；与焦点无关，
/// 第一响应者全程是窗口，所以 focusRingType / focusEffectDisabled 都管不到它。复刻探针（同配置 List +
/// 行内 contextMenu）截图实证：原样必现；把该方法对这张表改成空实现后框消失、菜单照常弹出。
/// 卡片自己有选中/悬停态，不需要这圈系统高亮。
enum MiddleListTable {
    weak static var table: NSTableView?

    /// 给 SwiftUI List 的表类补一个 `drawContextMenuHighlightForRow:` 覆写：是中栏这张表就不画，
    /// 其它表（侧栏等）照旧调 NSTableView 的原实现。只装一次；装在真实类上（跳过 KVO 动态子类，
    /// 直接改 isa 会让 KVO 失灵、探针里实测卡死）。
    private static var suppressorInstalled = false

    static func installContextMenuHighlightSuppressor(for table: NSTableView) {
        guard !suppressorInstalled else { return }
        let selector = NSSelectorFromString("drawContextMenuHighlightForRow:")
        guard let base = class_getInstanceMethod(NSTableView.self, selector) else { return }
        var cls: AnyClass? = object_getClass(table)
        while let current = cls, NSStringFromClass(current).contains("NSKVONotifying_") {
            cls = class_getSuperclass(current)
        }
        guard let target = cls, target != NSTableView.self else { return }
        typealias Draw = @convention(c) (NSTableView, Selector, Int) -> Void
        let callBase = unsafeBitCast(method_getImplementation(base), to: Draw.self)
        let override: @convention(block) (NSTableView, Int) -> Void = { view, row in
            let isMiddle = MainActor.assumeIsolated { view === MiddleListTable.table }
            if !isMiddle {
                callBase(view, selector, row)
            }
        }
        // 该类若已自带实现，class_addMethod 返回 false：此时不动它（宁可留框也不覆盖未知实现）
        suppressorInstalled = class_addMethod(
            target, selector, imp_implementationWithBlock(override), method_getTypeEncoding(base)
        )
    }
}

/// 放在 List 的 background 里。表在窗口视图树里是它的「同胞」而不是祖先，所以按窗口坐标找包住自己的那张
/// （侧栏那张不包住它，不会认错）；找到后关掉焦点框并登记。
private struct MiddleListTableTuner: NSViewRepresentable {
    func makeNSView(context: Context) -> TunerView {
        TunerView()
    }

    func updateNSView(_: TunerView, context: Context) {}

    final class TunerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            tune()
        }

        override func layout() {
            super.layout()
            tune()
        }

        /// 每次布局都会进来：已登记且仍是包住自己的那张表时只做一件幂等的赋值，不重搜
        private func tune() {
            guard let window else { return }
            if let current = MiddleListTable.table, current.window === window, contains(current) {
                current.focusRingType = .none
                return
            }
            MiddleListTable.table = nil
            guard let content = window.contentView,
                  let found = Self.table(in: content, containing: self) else { return }
            found.focusRingType = .none
            MiddleListTable.table = found
            MiddleListTable.installContextMenuHighlightSuppressor(for: found)
        }

        private func contains(_ table: NSTableView) -> Bool {
            let scroll = table.enclosingScrollView ?? table
            return scroll.convert(scroll.bounds, to: nil).contains(convert(bounds, to: nil))
        }

        private static func table(in root: NSView, containing view: NSView) -> NSTableView? {
            let frame = view.convert(view.bounds, to: nil)
            var stack = [root]
            while let candidate = stack.popLast() {
                if let table = candidate as? NSTableView {
                    let scroll = table.enclosingScrollView ?? table
                    if scroll.convert(scroll.bounds, to: nil).contains(frame) {
                        return table
                    }
                }
                stack.append(contentsOf: candidate.subviews)
            }
            return nil
        }
    }
}

// MARK: - 列表顶 / 底的留白行（透明，随内容滚动）

/// `.contentMargins(…, for: .scrollContent)` 对 macOS 的 List 行位置不起作用（复刻探针实测：
/// 设 16 与设 0，首行都贴在工具栏下 2pt），上下的留白只能用占位行。高度由调用方扣掉卡片行自带的
/// 半行距，首张卡到工具栏、末张卡到窗口底正好等于 Design.Metrics.listEdgePadding。
private struct ListEdgeSpacer: View {
    let height: CGFloat

    var body: some View {
        Color.clear
            .frame(height: height)
            .plainListRow(EdgeInsets())
            .accessibilityHidden(true)
    }
}

// MARK: - 工具栏常亮底（macOS 26+：顶边滚动边缘效果取 hard）

/// 分节栏（safeAreaBar）拿掉后，顶边的滚动边缘效果退回默认的 soft——工具栏只有在内容滚到它下面时才有底，
/// 静止时看着像没有背景（2026-11-23 用户：「toolbar 的背景没了」）。hard = 不论有没有内容滚到下面都常亮，
/// 与原先 safeAreaBar 在场时的效果一致；更早系统的工具栏本来就有底，不用管。
private struct SteadyToolbarBackdrop: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content
        }
    }
}

// MARK: - 分节栏（macOS 26+ safeAreaBar：系统滚动边缘效果延伸到栏下，与工具栏一体；网格在用——

// 列表的分节名已并入中栏标题第二行，2026-11-23）

struct TimeBandBar: ViewModifier {
    let name: String?
    /// 栏内文字左缘：列表对齐卡片内文字，网格对齐卡片外缘
    var leadingInset: CGFloat = Design.Spacing.md + Design.Spacing.xs

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), let name {
            content.safeAreaBar(edge: .top) {
                Text(name)
                    .font(Design.Font.listSectionHeader)
                    .foregroundStyle(Design.Palette.ink)
                    .padding(.leading, leadingInset)
                    .padding(.trailing, Design.Metrics.scrollerGutter)
                    .padding(.vertical, Design.Spacing.xs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.15), value: name)
                    .accessibilityAddTraits(.isHeader)
            }
        } else {
            content
        }
    }
}

// MARK: - 空态 / 错误态（同文件扩展，保持类型体精简）

extension WikiListView {
    // MARK: 空态（检索无命中 / 目录空 / 星标空分开说）

    private var emptyState: some View {
        let kind = emptyKind
        return VStack(spacing: Design.Spacing.lg) {
            Image(systemName: kind.symbol)
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(Design.Palette.inkTertiary)
            Text(kind.title)
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
                .multilineTextAlignment(.center)
            VStack(spacing: Design.Spacing.sm) {
                Text(kind.reason(total: library.totalCount))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                Text(kind.hint(total: library.totalCount))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button {
                performEmptyAction(kind)
            } label: {
                Text(kind.action)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(Design.PrimaryButtonStyle())
            .accessibilityIdentifier("wiki-list-empty-action")
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(kind.title)。\(kind.reason(total: library.totalCount))")
        .accessibilityIdentifier("wiki-list-empty")
    }

    private var emptyKind: EmptyKind {
        if !library.query.isEmpty {
            return .search(library.query)
        }
        switch library.scope {
        case .all:
            return .library
        case .starred:
            return .starred
        case .inbox:
            return .inbox
        case let .directory(path):
            return .directory(path)
        case let .tag(tag):
            return .tag(tag)
        }
    }

    private func performEmptyAction(_ kind: EmptyKind) {
        switch kind {
        case .search, .directory, .tag:
            clearFilters()
        case .inbox, .starred:
            library.scope = .all
        case .library:
            quickCapture.requestBegin()
        }
    }

    // MARK: 错误（parse 失败：深红描边 + 深红底浅色文案）

    private var errorBanner: some View {
        Button {
            showFailures = true
        } label: {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: Design.Metrics.rowIconSize))
                    .foregroundStyle(Design.Palette.danger)
                Text("\(library.failures.count) 个文件无法解析")
                    .font(Design.Font.caption.weight(.semibold))
                    .foregroundStyle(Design.Palette.errorText)
                Spacer(minLength: 0)
                Text("查看")
                    .font(Design.Font.buttonSmall)
                    .foregroundStyle(Design.Palette.accent)
            }
            .padding(.horizontal, Design.Spacing.md)
            .frame(height: Design.Metrics.buttonHeight)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .fill(Design.Palette.errorBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .stroke(Design.Palette.errorBorder, lineWidth: Design.Metrics.hairlineWidth)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listColumnInsets()
        .padding(.bottom, Design.Spacing.sm)
        .accessibilityIdentifier("wiki-parse-banner")
    }

    private var errorState: some View {
        VStack(spacing: Design.Spacing.lg) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(Design.Palette.danger)
            Text("无法读取资料库")
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
            Text("\(library.failures.count) 个 Markdown 文件解析失败。修正 frontmatter 后重试，文件本身不会丢。")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.errorText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Design.Spacing.sm) {
                Button("重试") { library.refresh() }
                    .buttonStyle(Design.PrimaryButtonStyle())
                    .accessibilityIdentifier("wiki-list-error-retry")
                Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
                    .buttonStyle(Design.QuietButtonStyle())
            }
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
        .accessibilityIdentifier("wiki-list-error")
    }

    private func failureDetail() -> String {
        let shown = library.failures.prefix(10)
        var lines = shown.map { "\($0.path) — \($0.reason)" }
        let rest = library.failures.count - shown.count
        if rest > 0 {
            lines.append("…另 \(rest) 条")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: ⌘⌫ 删除选中（编辑文本/搜索框聚焦时放行系统按键）

    private func installDeleteMonitor() {
        guard deleteMonitor == nil else { return }
        deleteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isDeleteShortcut(event), let item = library.selection else { return event }
            pendingDelete = item
            return nil
        }
    }

    private func isDeleteShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), !searchFocused, !isTextEditing else { return false }
        return event.charactersIgnoringModifiers == "\u{7F}"
    }

    private func removeDeleteMonitor() {
        if let deleteMonitor {
            NSEvent.removeMonitor(deleteMonitor)
            self.deleteMonitor = nil
        }
    }

    /// 当前键盘焦点是否落在可编辑文本上：编辑正文时 ⌘⌫ 应交给文本系统。
    private var isTextEditing: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }
}

// MARK: - 空态分类

private enum EmptyKind {
    case search(String)
    case inbox
    case starred
    case directory(String)
    case tag(String)
    case library

    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .inbox: "tray"
        case .starred: "star"
        case .directory: "folder"
        case .tag: "tag"
        case .library: "tray.and.arrow.down"
        }
    }

    var title: String {
        switch self {
        case .search: "没有匹配的条目"
        case .inbox: "待整理已清空"
        case .starred: "还没有星标"
        case .directory: "这个目录还没有条目"
        case .tag: "这个标签还没有条目"
        case .library: "资料库还没有条目"
        }
    }

    func reason(total: Int) -> String {
        switch self {
        case let .search(query): "「\(query)」没有出现在标题、正文、标签或链接里。"
        case .inbox: "新收下的链接会先落在这里，等 agent 归位。"
        case .starred: "在任意条目上点星，常用内容会集中到这里。"
        case .directory: "agent 归位后，条目会按真实文件层级出现在这里。"
        case .tag: "给条目补上这个标签后，这里会按真实计数出现。"
        case .library: "按 ⌘⇧C 收下第一条链接或名称。"
        }
    }

    func hint(total: Int) -> String {
        switch self {
        case .search, .directory, .tag: "清除筛选可回到全部 \(total) 条。"
        case .inbox: "按 ⌘⇧C 收录下一条，再让 agent 归位。"
        case .starred: "星标独立于目录，不会移动文件。"
        case .library: "收录会先进入待整理。"
        }
    }

    var action: String {
        switch self {
        case .search, .directory, .tag: "清除搜索与目录筛选"
        case .inbox, .starred: "浏览全部条目"
        case .library: "收录第一条"
        }
    }
}

// MARK: - 加载骨架（列表形，1:1 行高，1.6s 呼吸，reduced-motion 静态）

private struct ListSkeletonView: View {
    @Environment(\.designDensity) private var density

    var body: some View {
        ScrollView {
            LazyVStack(spacing: density.listRowSpacing) {
                ForEach(0 ..< Design.Metrics.skeletonRowCount, id: \.self) { _ in
                    SkeletonRow()
                }
            }
            .listColumnInsets()
            // 与真列表四边留白一致（ListEdgeSpacer / listEdgePadding）
            .padding(.vertical, Design.Metrics.listEdgePadding)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载条目")
        .accessibilityIdentifier("wiki-list-loading")
    }
}

private struct SkeletonRow: View {
    @Environment(\.designDensity) private var density
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            HStack(spacing: Design.Spacing.sm) {
                SkeletonBar(width: Design.Metrics.monogramWidth, height: Design.Metrics.monogramWidth)
                SkeletonBar(width: nil, height: Design.Metrics.skeletonTitleHeight)
                    .frame(maxWidth: Design.Metrics.skeletonTitleMaxWidth)
                Spacer(minLength: 0)
                SkeletonBar(width: Design.Metrics.starHitSize, height: Design.Metrics.ledSize)
            }
            SkeletonBar(width: nil, height: Design.Metrics.skeletonSummaryHeight)
            SkeletonBar(width: nil, height: Design.Metrics.skeletonMetaHeight)
                .frame(maxWidth: Design.Metrics.skeletonMetaMaxWidth)
            Spacer(minLength: 0)
            HStack {
                SkeletonBar(width: Design.Metrics.skeletonMetaMaxWidth / 2, height: Design.Metrics.skeletonMetaHeight)
                Spacer(minLength: 0)
                SkeletonBar(width: Design.Metrics.skeletonDateWidth, height: Design.Metrics.skeletonMetaHeight)
            }
        }
        .padding(Design.Spacing.md)
        .frame(minHeight: density.cardMinHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                .fill(Design.Palette.raised)
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                        .stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth)
                )
        )
        .opacity(reduceMotion ? Design.Metrics.skeletonStaticOpacity : (lit ? Design.Metrics.skeletonLitOpacity : Design.Metrics.skeletonDimOpacity))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(Design.Motion.skeleton) { lit = true }
        }
    }
}

private struct SkeletonBar: View {
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
            .fill(Design.Palette.raised)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

// MARK: - 藏品卡片（标题行 + 摘要 + 元信息脚行；悬停不变色，只有选中改底）

private struct WikiElementRow: View, Equatable {
    @Environment(\.designDensity) private var density
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.controlActiveState) private var activeState

    let item: WikiItem
    let isSelected: Bool
    let onOpen: (URL) -> Void
    let onToggleStar: () -> Void
    let onSelect: () -> Void
    let onDelete: () -> Void

    /// 只比内容与选中态：回调是闭包、每次都是新值，参与比较会让行永远「变了」
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.isSelected == rhs.isSelected
    }

    private var selected: Bool {
        isSelected
    }

    private var host: String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    private var summary: String {
        let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return description.isEmpty ? (item.site ?? host ?? "") : description
    }

    private struct DirectoryBadge {
        let icon: String
        let text: String
        let isInbox: Bool
    }

    private var dirDisplay: DirectoryBadge {
        let dir = (item.path as NSString).deletingLastPathComponent
        if dir == "_inbox" {
            return DirectoryBadge(icon: "tray.and.arrow.down", text: "待整理", isInbox: true)
        }
        if dir.isEmpty {
            return DirectoryBadge(icon: "tray.full", text: "根目录", isInbox: false)
        }
        return DirectoryBadge(icon: "folder", text: dir, isInbox: false)
    }

    private var metaColor: SwiftUI.Color {
        selected ? Design.Palette.inkSecondary : Design.Palette.inkTertiary
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
    }

    var body: some View {
        // 星标浮在右上角（点击不冒泡到选卡）；卡内顶行给 [LED+星标] 让位
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: Design.Metrics.cardInnerSpacing) {
                // 上：favicon + 标题 …… 状态 LED +（让位给）星标
                HStack(spacing: Design.Spacing.sm) {
                    SiteLogoView(host: host, size: Design.Metrics.monogramWidth)
                    Text(item.title)
                        .font(Design.Font.cardTitle)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    Spacer(minLength: Design.Spacing.sm)
                    if let status = item.status {
                        Circle()
                            .fill(statusColor(status))
                            .frame(width: Design.Metrics.ledSize, height: Design.Metrics.ledSize)
                            .accessibilityLabel("状态：\(status.title)")
                    }
                    Color.clear.frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                }
                // 中：摘要（弹性占位，把脚行压向卡底）
                if !summary.isEmpty {
                    Text(summary)
                        .font(Design.Font.cardSummary)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
                // 下：目录 · 标签 | 日期
                footer
            }
            .padding(.horizontal, Design.Spacing.md)
            .padding(.vertical, Design.Metrics.cardVerticalPadding)
            .frame(minHeight: density.cardMinHeight, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(cardShape)
            // 单击选中、双击打开合成一个手势：按系统点击计数分派。两个 onTapGesture 叠用时
            // 单击要等双击超时才触发（选中迟钝），且每张卡多挂一套手势与追踪区
            .onTapGesture {
                if NSApp.currentEvent?.clickCount == 2 {
                    if let url = item.url.flatMap(URL.init(string:)) {
                        onOpen(url)
                    }
                } else {
                    onSelect()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(selected ? "已选中" : "")
            .accessibilityAction { onSelect() }
            .accessibilityIdentifier("wiki-row-\(item.id)")

            starButton
                .padding(.horizontal, Design.Spacing.xs)
                .padding(.vertical, Design.Metrics.cardStarInset)
        }
        .background(cardShape.fill(cardFill))
        .overlay(cardShape.stroke(cardBorder, lineWidth: Design.Metrics.hairlineWidth))
        .contextMenu {
            if let url = item.url.flatMap(URL.init(string:)) {
                Button("打开原链接") { onOpen(url) }
                Button("拷贝链接") { linkOpener.copy(url.absoluteString) }
            }
            Button(item.starred ? "取消星标" : "星标") { onToggleStar() }
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wiki-row-container-\(item.id)")
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            HStack(spacing: Design.Spacing.xs) {
                Image(systemName: dirDisplay.icon)
                    .font(.system(size: Design.Metrics.rowIconSize))
                    .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : metaColor)
                Text(dirDisplay.text)
                    .font(Design.Font.cardMeta)
                    .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : metaColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !item.tags.isEmpty {
                Text(tagsText)
                    .font(Design.Font.cardMeta)
                    .foregroundStyle(metaColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: Design.Spacing.sm)
            Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                .font(Design.Font.cardMeta)
                .foregroundStyle(metaColor)
                .lineLimit(1)
        }
    }

    private var tagsText: String {
        let shown = item.tags.prefix(Design.Metrics.rowTagLimit).map { "#\($0)" }
        let rest = item.tags.count - shown.count
        return rest > 0 ? shown.joined(separator: " ") + " +\(rest)" : shown.joined(separator: " ")
    }

    // MARK: 状态与卡片皮

    private func statusColor(_ status: ItemStatus) -> SwiftUI.Color {
        switch status {
        case .wants: Design.Palette.statusWants
        case .tried: Design.Palette.statusTried
        case .using: Design.Palette.statusUsing
        case .abandoned: Design.Palette.statusAbandoned
        }
    }

    /// 悬停不改底（原生列表没有 hover 高亮，这是最像网页的信号）；只有选中改底
    private var cardFill: SwiftUI.Color {
        if selected {
            return isActive ? Design.Palette.selection : Design.Palette.selectionInactive
        }
        return Design.Palette.raised
    }

    private var cardBorder: SwiftUI.Color {
        if selected {
            return isActive ? Design.Palette.accent.opacity(0.5) : Design.Palette.hairlineStrong
        }
        return Design.Palette.hairline
    }

    /// 窗口失焦：选中退成系统未强调灰（原生行为）
    private var isActive: Bool {
        activeState != .inactive
    }

    private var starButton: some View {
        Button(action: onToggleStar) {
            Image(systemName: item.starred ? "star.fill" : "star")
                .font(Design.Font.star)
                .foregroundStyle(item.starred ? Design.Palette.star : Design.Palette.inkTertiary)
                .frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 不挂 .help：每张卡的悬停提示都是一个鼠标追踪区，滚动时整批重算（2026-11-14 实测）
        .accessibilityLabel(item.starred ? "取消星标" : "星标")
        .accessibilityIdentifier("wiki-row-star-\(item.id)")
    }

    private var accessibilityLabel: String {
        var parts = [item.title]
        if !summary.isEmpty {
            parts.append(summary)
        }
        if let status = item.status {
            parts.append("状态 \(status.title)")
        }
        parts.append(dirDisplay.text)
        parts.append(item.created.formatted(.dateTime.year().month().day()))
        return parts.joined(separator: "，")
    }
}

// MARK: - 中栏左右内边距（右缘让出滚动条：DESIGN.md「滚动条永远留位」）

private extension View {
    /// 系统 List 行去掉一切系统装饰：无分隔线、无行底色，行内缩由调用方给
    func plainListRow(_ insets: EdgeInsets) -> some View {
        listRowInsets(insets)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// 不在 List 里的内容（骨架屏 / 解析失败横幅）：直接取到栏边缘的距离，与卡片左右缘对齐
    func listColumnInsets() -> some View {
        padding(.horizontal, Design.Metrics.listEdgePadding)
    }
}
