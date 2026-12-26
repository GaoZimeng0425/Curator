import AppKit
import SwiftUI

// MARK: - 条目详情（三栏 Wiki 右栏 · 层级重排）

//
// 2026-11-15 原生化：条目动作（打开 / 拷贝 / 编辑 / 删除）进窗口工具栏，由系统绘制；
// 内容区只留内容——面包屑与 meta（系统字）→ 标题 → 状态（自绘胶囊四段）→ 正文。
// 2026-11-21 状态四段与「正文|原文」切换换自绘胶囊分段（quaternary 槽 + raised 浮起滑块），
// 切换不再独占页头下的一行：并入页头右缘，滚动收起时滑移到标题行右缘、保持常驻。
// 预览默认渲染 Markdown；编辑经 400ms 防抖落盘（FileStore 原子写），切换/离开前强制 flush。

struct WikiDetailView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density
    @Environment(\.showsCaptureButton) private var showsCaptureButton
    /// 编辑状态：网格模式由场景层持有（编辑按钮在网格工具栏），列表模式用本地状态
    @Environment(\.detailEditing) private var sharedEditing
    /// 网格模式的浮层自带系统材质：详情不铺底色，透出材质
    @Environment(\.detailInFloatingPanel) private var inFloatingPanel

    @State private var loadedID: String?
    @State private var localEditing = false
    @State private var draft = ItemDraft()
    /// 草稿上次读入或存下时的样子：和它不同的字段才是用户改的，才写回
    @State private var savedDraft = ItemDraft()
    @State private var saveTask: Task<Void, Never>?
    @State private var pendingDelete: WikiItem?
    /// 就地保存失败走系统弹窗（原 toast 的错误分支）
    @State private var saveErrorText: String?
    /// 正文滚动后页头收成两行（面包屑 / 标题·描述·标签），回到顶部展开
    @State private var headerCollapsed = false
    /// 详情栏宽度：窄于 searchCollapseWidth 时工具栏搜索框收成放大镜
    @State private var detailWidth: CGFloat = .infinity
    /// 正文/原文切换（2026-11-20）：原文 = 隔离 WebView 原样渲染原地址；
    /// 条目切换随 .id(item.id) 整树重建自然归位正文态
    @State private var bodyMode: BodyMode = .markdown
    @Namespace private var headerSpace

    private nonisolated enum BodyMode: Sendable {
        case markdown
        case original
    }

    /// 只读预览一条不在库里的条目（来源目录「B 站」「Dia」里还没收藏的视频 / 网址）：页头、正文、播放区与库里的条目
    /// 是同一个组件（2026-11-29 用户：「为什么收藏里的 B 站详情和 B 站里详情不一样啊」——此前来源目录另写了一套详情）。
    /// 预览时写库的动作（星标 / 状态 / 编辑 / 重新收集 / 面包屑跳转）不出现；页头右缘（库里放星标的位置）
    /// 放调用方给的动作（「收藏」等）。
    private let previewItem: WikiItem?
    /// 指定查看库里某一条（图谱浮层用：仍是完整的库条目详情，可星标/改状态，不依赖列表选中项）
    private let inspectedItemID: String?
    /// 只读查看一页 Wiki（2026-12-02 用户：「为什么 wiki 详情没有复用收藏的? 我觉得是可以复用的啊」——
    /// 此前 Wiki 页另写了一套只有标题和正文的阅读视图）：把页投影成一条只读条目，走和条目、收藏同一套页头与正文
    private var previewPage: WikiPage?
    /// Wiki 页正文里点条目链接 / 页互链的去向；nil = 回到「全部」并选中那一条 / 进 Wiki 读那一页
    private var pageLinkHandlers: PageLinkHandlers?
    private let previewActions: AnyView?

    init() {
        previewItem = nil
        inspectedItemID = nil
        previewActions = nil
    }

    init(previewing item: WikiItem, @ViewBuilder actions: () -> some View) {
        previewItem = item
        inspectedItemID = nil
        previewActions = AnyView(actions())
    }

    init(inspecting itemID: String, @ViewBuilder actions: () -> some View) {
        previewItem = nil
        inspectedItemID = itemID
        previewActions = AnyView(actions())
    }

    /// 此刻显示的条目：Wiki 页的投影 → 预览的那条 → 指定查看的库条目 → 库里选中的那条
    private var displayedItem: WikiItem? {
        if let previewPage {
            return pageProjection(previewPage)
        }
        if let previewItem {
            return previewItem
        }
        if let inspectedItemID {
            return library.item(id: inspectedItemID)
        }
        return library.selection
    }

    /// 只读模式（来源目录的预览、Wiki 页）：不出现写库的动作，也不会把草稿写回库
    private var isPreview: Bool {
        previewItem != nil || previewPage != nil
    }

    private var editingBinding: Binding<Bool> {
        sharedEditing ?? $localEditing
    }

    private var isEditing: Bool {
        get { editingBinding.wrappedValue }
        nonmutating set { editingBinding.wrappedValue = newValue }
    }

    var body: some View {
        Group {
            if let item = displayedItem {
                content(for: item)
                    .id(item.id)
                    .onAppear { load(item) }
                    .onDisappear { flush() }
                    // 正在编辑时正文在库里被换了（重新收集 / agent）：用户没动过正文就跟上，动过的以用户的为准
                    .onChange(of: item.body) { _, body in
                        if draft.body == savedDraft.body {
                            draft.body = body
                            savedDraft.body = body
                        }
                    }
            } else {
                // 空选态也包一层不可滚的 ScrollView：系统只在有滚动视图时用柔和的边缘效果，
                // 没有滚动视图时工具栏退回深色底 ＋ 亮分隔线，盖住 ToolbarBand（2026-11-26 实测）
                ScrollView {
                    noSelection
                        .containerRelativeFrame([.horizontal, .vertical])
                }
                .scrollDisabled(true)
                .modifier(ToolbarBandBar(fill: Design.Palette.surfaceDetail))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DetailBackdrop(isFloating: inFloatingPanel))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { detailWidth = $0 }
        // 列表模式工具栏（2026-11-26 用户裁决，requirements §5.0 P6）：[列表/网格] 贴左；
        // [打开 · 更多] [＋收录] [搜索框] 贴右。搜索框是自绘的（ToolbarSearchField）——系统 .searchable
        // 前自带一段弹性空隙，任何弹性间隔都和它平分空间，工具只能停在正中，贴不到搜索框旁（11-26 探针实测 7 种写法）。
        // 各自独立胶囊，声明序即视觉序。网格模式整簇由网格挂（详情在可收起的浮层里，挂在这里会随收起错位 / 残留）。
        .toolbar {
            if showsCaptureButton {
                ToolbarItem(placement: .primaryAction) {
                    LayoutModePicker()
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                }
                // 没有选中时整组照常出现、置灰，工具栏不跳
                ItemActionsToolbar(
                    item: library.selection,
                    isEditing: editingBinding,
                    onOpen: { linkOpener.open($0) },
                    onCopy: { linkOpener.copy($0.absoluteString) },
                    onEdit: { isEditing = true },
                    onDelete: { pendingDelete = $0 }
                )
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        quickCapture.requestBegin()
                    } label: {
                        // 纯加号：与同簇的细线图标一路（plus.circle.fill 是实心圆，比邻居重一档）
                        Label("收录", systemImage: "plus")
                    }
                    .help("打开快捷收录面板，剪贴板链接自动预填")
                    .accessibilityIdentifier("wiki-add-button")
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    ToolbarSearchField(collapsible: detailWidth < Design.Metrics.searchCollapseWidth)
                }
            }
        }
        // 卡片右键「编辑」：卡片先选中，再经通知让详情进编辑态
        .onReceive(NotificationCenter.default.publisher(for: .curatorBeginEdit)) { note in
            if !isPreview, let id = note.object as? String, id == library.selectedID {
                isEditing = true
            }
        }
        // 「完成」可能来自网格工具栏：退出编辑即落盘
        .onChange(of: isEditing) { wasEditing, editing in
            if wasEditing, !editing {
                flush()
            } else if editing, let item = displayedItem {
                // 打开以后正文可能刚被后台补上、或被 agent 改过：开始编辑时按库里现在的来
                loadDraft(item)
            }
        }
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
                    flush()
                    try? library.delete(id: item.id)
                    pendingDelete = nil
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("文件会移入系统废纸篓，可恢复。")
        }
        .alert(
            "保存失败",
            isPresented: Binding(
                get: { saveErrorText != nil },
                set: {
                    if !$0 {
                        saveErrorText = nil
                    }
                }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(saveErrorText ?? "")
        }
    }

    // MARK: 内容

    /// 页头固定：标题 / meta / 状态 / 正文·原文切换挂在 safeAreaBar 上，正文在其下滚动；
    /// 页头背后与工具栏共用一条 ToolbarBand（与中栏同一条，见 PinnedHeaderBar）。
    /// 更早系统没有 safeAreaBar：退回 safeAreaInset + 系统栏材质。
    /// 原文态（2026-11-20）：滚动内容区整幅换成 OriginalPagePane——WebView 自持
    /// 滚动（不做 ScrollView 嵌 WebView 的高度测量），页头与切换控件保持固定。
    private func content(for item: WikiItem) -> some View {
        VStack(spacing: 0) {
            Group {
                if !isEditing, bodyMode == .original, let url = originalURL(for: item) {
                    originalPageSection(url: url)
                } else {
                    markdownScrollContent(item)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .modifier(PinnedHeaderBar {
            // 页头占满详情栏，只留 contentPadding 内边距；最大宽只管下面的正文（2026-11-26 用户：
            // 「应该只有正文有最大宽度，而且应该居中」）。别再把页头也套进 detailMaxWidth。
            // 收起态底距压半档（md→sm），整体高度再收一截
            let compact = headerCollapsed && !isEditing
            header(item, compact: compact)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, density.contentPadding)
                .padding(.top, compact ? Design.Spacing.sm : Design.Spacing.md)
                .padding(.bottom, compact ? Design.Spacing.sm : Design.Spacing.md)
        })
    }

    /// 正文/编辑态的滚动内容区（原 content 主体，原文态分出后独立成方法）
    private func markdownScrollContent(_ item: WikiItem) -> some View {
        ScrollView {
            Group {
                if isEditing {
                    editorSection(item)
                } else {
                    DetailImageScope { previewSection(item) }
                }
            }
            // 内容区占满详情栏（与页头同宽）；最大宽只套在最下面的 Markdown 正文上（见 previewSection）
            // 栏底只在最外层铺一次（DetailBackdrop），这里不再自画底色
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, density.contentPadding)
            .padding(.top, Design.Spacing.lg)
            .padding(.bottom, density.contentPadding)
        }
        // 只在越过阈值时回调（三态），滚动中不逐帧改状态
        .onScrollGeometryChange(for: HeaderScrollZone.self) { geometry in
            HeaderScrollZone(offset: geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, zone in
            let collapse: Bool? = switch zone {
            case .top: false
            case .past: true
            case .between: nil
            }
            if let collapse, collapse != headerCollapsed {
                withAnimation(Design.Motion.headerCollapse) { headerCollapsed = collapse }
            }
        }
    }

    /// 原文态内容区：隔离 WebView 填满剩余空间，圆角与既有内容件同口径
    private func originalPageSection(url: URL) -> some View {
        OriginalPagePane(url: url, onOpenExternal: { linkOpener.open($0) })
            .padding(.horizontal, density.contentPadding)
            .padding(.top, Design.Spacing.md)
            .padding(.bottom, Design.Spacing.sm)
            .clipShape(RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous))
    }

    /// 「正文 | 原文」胶囊切换（自绘；原文 = 原样渲染原地址；一律 11pt 小档，§5.0 P1）
    private func bodyModePicker() -> some View {
        CapsuleSegmentPicker(
            segments: [
                CapsuleSegment(value: BodyMode.markdown, title: "正文"),
                CapsuleSegment(value: BodyMode.original, title: "原文"),
            ],
            selection: Binding(
                get: { Optional(bodyMode) },
                set: {
                    if let mode = $0 {
                        bodyMode = mode
                    }
                }
            ),
            identifier: "wiki-detail-content-mode",
            compact: true
        )
    }

    /// 原文可用的条件：条目带 http(s) 直链（非 http(s) 不给「原文」态）
    private func originalURL(for item: WikiItem) -> URL? {
        guard let url = item.url.flatMap(URL.init(string:)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }

    private func detailHost(for item: WikiItem) -> String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    // MARK: 页头（§5.0 P1：meta 一行 / 标题 / 控件行，正文是主角）

    /// 展开：meta 一行（面包屑 · 类型 · 站点 · 日期）/ 标题（最多两行）/ 控件行（状态四段 · 标签 …… 正文·原文 · 星标）；
    /// 收起：meta / 标题一行 + 正文·原文 · 星标。一句话描述不在页头，挪到正文列顶部作导语（previewSection）。
    /// 控件一律 11pt 小档（CapsuleSegmentPicker compact），不和标题抢；标题始终是同一个视图，只换字号；
    /// 切换与星标用 matchedGeometryEffect 在两处位置间移动；编辑态不收起（保住输入焦点）。
    private func header(_ item: WikiItem, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(
                alignment: .leading,
                spacing: compact ? Design.Metrics.detailHeaderSpacingCompact : Design.Metrics.detailHeaderGroupSpacing
            ) {
                metaLine(item)

                HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
                    titleView(item, compact: compact)
                        .layoutPriority(2)
                    if compact {
                        Spacer(minLength: Design.Spacing.sm)
                        if showsBodyMode(item) {
                            headerBodyModePicker()
                        }
                        trailingControls(item)
                    }
                }
            }

            if !compact {
                HStack(alignment: .center, spacing: Design.Spacing.md) {
                    if !isPreview {
                        StatusSegmentRow(item: item)
                            .transition(.opacity)
                    }
                    if !item.tags.isEmpty {
                        tagsText(item)
                    }
                    Spacer(minLength: Design.Spacing.sm)
                    if showsBodyMode(item) {
                        headerBodyModePicker()
                    }
                    trailingControls(item)
                }
                .padding(.top, Design.Metrics.detailHeaderControlsGap)
            }
        }
    }

    /// 页头右缘：库里选中的条目放「在图谱中查看」与星标；图谱浮层里同时追加调用方动作；
    /// 预览的条目不在库里、没有星标可打，那个位置放调用方给的动作
    @ViewBuilder
    private func trailingControls(_ item: WikiItem) -> some View {
        if isPreview {
            if let previewActions {
                previewActions
            }
        } else {
            HStack(spacing: Design.Spacing.xs) {
                if let previewActions {
                    previewActions
                }
                DetailGraphButton(itemID: item.id)
                headerStarButton(item)
            }
        }
    }

    private func headerStarButton(_ item: WikiItem) -> some View {
        starButton(item)
            .matchedGeometryEffect(id: "star", in: headerSpace)
    }

    /// 页头两处共用的切换实例（展开=标签行右端 / 收起=标题行右缘 Compact 档，matchedGeometry 滑移）
    private func headerBodyModePicker() -> some View {
        bodyModePicker()
            .matchedGeometryEffect(id: "bodyMode", in: headerSpace)
    }

    /// 切换的呈现条件：非编辑且带 http(s) 直链（原文态的前提）
    private func showsBodyMode(_ item: WikiItem) -> Bool {
        !isEditing && originalURL(for: item) != nil
    }

    @ViewBuilder
    private func titleView(_ item: WikiItem, compact: Bool) -> some View {
        if isEditing {
            TextField("标题", text: bound(to: $draft.title))
                .font(Design.Font.detailTitle)
                .textFieldStyle(.plain)
                .tint(Design.Palette.accent)
                .foregroundStyle(Design.Palette.ink)
                .accessibilityIdentifier("wiki-detail-title-field")
        } else {
            Text(item.title)
                // 方向 3：展开态是展示字（32 粗、字距收紧），收起态回到 15 半粗
                .font(.system(
                    size: compact ? Design.Font.detailTitleCompactSize : Design.Font.detailTitleSize,
                    weight: compact ? .semibold : .bold
                ))
                .tracking(compact ? 0 : -0.6)
                .foregroundStyle(Design.Palette.ink)
                .lineLimit(compact ? 1 : Design.Metrics.detailTitleLineLimit)
                .truncationMode(.tail)
                .textSelection(.enabled)
        }
    }

    /// 一句话描述：正文列顶部的导语，随正文滚动（不占页头，§5.0 P1）
    private func leadText(_ description: String) -> some View {
        Text(description)
            .font(Design.Font.detailSubtitle)
            .foregroundStyle(Design.Palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .accessibilityIdentifier("wiki-detail-subtitle")
    }

    private func tagsText(_ item: WikiItem) -> some View {
        Text(item.tags.map { "#\($0)" }.joined(separator: "  "))
            .font(Design.Font.detailMeta)
            .foregroundStyle(Design.Palette.inkTertiary)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func summary(of item: WikiItem) -> String? {
        let text = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    /// meta 段间「 · 」（既有口径：三级字弱化透明度，连接符沿用不改）
    private var metaSeparator: some View {
        Text("·")
            .foregroundStyle(Design.Palette.inkTertiary.opacity(Design.Metrics.metaSeparatorOpacity))
    }

    /// 段样式分立（PR5.4）：author=既有 detailMeta 常规字重；时长=metaMono
    /// 12pt monospacedDigit（与 author 同字号仅数字渲染差异，评审 N-01——不复用无
    /// monospacedDigit 的 detailMeta）
    @ViewBuilder
    private func metaSegmentText(_ segment: MetaSegment) -> some View {
        switch segment {
        case let .author(author):
            Text(author)
                .foregroundStyle(Design.Palette.inkSecondary)
                .lineLimit(1)
        case let .duration(duration):
            Text(duration)
                .font(Design.Font.metaMono)
                .foregroundStyle(Design.Palette.inkSecondary)
        }
    }

    private func starButton(_ item: WikiItem) -> some View {
        Button {
            _ = try? library.toggleStar(id: item.id)
        } label: {
            Image(systemName: item.starred ? "star.fill" : "star")
                .font(Design.Font.star)
                .foregroundStyle(item.starred ? Design.Palette.star : Design.Palette.inkTertiary)
                .frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.starred ? "取消星标" : "星标")
        .accessibilityLabel(item.starred ? "取消星标" : "星标")
        .accessibilityIdentifier("wiki-detail-star")
    }
}

/// Wiki 页正文里点条目链接 / 页互链的去向（调用方不传 = 库里的默认去向）
private struct PageLinkHandlers {
    var openItem: ((String) -> Void)?
    var openPage: ((String) -> Void)?
}

// MARK: - meta 行视频段（US5.2：段模型带样式归属，非裸字符串）

/// 详情 meta 行的可选视频段：author（UP 主）/ duration（时长标签）。
/// 段独立缺席独立隐藏（AC5.2.1/PR5.4）；显隐构造收在 metaSegments(item:) 纯函数，
/// 契约测试直接钉四态。
nonisolated enum MetaSegment: Equatable, Hashable {
    /// UP 主/频道名：渲染用既有 detailMeta 常规字重
    case author(String)
    /// 时长标签（u1 durationLabel，mm:ss / h:mm:ss）：渲染用 metaMono monospacedDigit
    case duration(String)

    /// 纯函数（AC5.2.1）：author 去首尾空白后非空 → author 段；durationLabel 非 nil
    /// （u1 已把 0/负折为 nil）→ duration 段；缺席即不出段，渲染层不猜。
    static func metaSegments(item: WikiItem) -> [MetaSegment] {
        var segments: [MetaSegment] = []
        if let author = item.author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
            segments.append(.author(author))
        }
        if let durationLabel = item.durationLabel {
            segments.append(.duration(durationLabel))
        }
        return segments
    }
}

// MARK: - 预览 / 编辑（同文件扩展，保持类型体精简）

extension WikiDetailView {
    // MARK: Wiki 页（与条目、来源目录的收藏是同一个组件）

    /// 只读查看一页 Wiki：页头右缘放调用方给的动作；正文里的条目链接与页互链可点，去向可由调用方指定
    /// （图谱浮层里就地换成那一条，别处回到「全部」并选中）
    init(
        wikiPage page: WikiPage,
        onOpenItem: ((String) -> Void)? = nil,
        onOpenWikiPage: ((String) -> Void)? = nil,
        @ViewBuilder actions: () -> some View
    ) {
        previewItem = nil
        inspectedItemID = nil
        previewPage = page
        pageLinkHandlers = PageLinkHandlers(openItem: onOpenItem, openPage: onOpenWikiPage)
        previewActions = AnyView(actions())
    }

    /// 把一页 Wiki 投影成详情视图吃的只读条目：正文是渲染后的 markdown（条目引用 / 页互链已换成链接），
    /// 摘要作一句话描述（正文列顶部的导语），收录日期 = 更新时间；编号带 wiki: 前缀，不会和库条目混
    private func pageProjection(_ page: WikiPage) -> WikiItem {
        WikiItem(
            id: "wiki:\(page.slug)",
            title: page.title,
            type: .article,
            created: page.updated,
            description: page.summary.isEmpty ? nil : page.summary,
            body: WikiPageRender.markdown(
                page.body,
                title: { library.item(id: $0)?.title },
                pageTitle: { library.page(slug: $0)?.title }
            ),
            path: "_wiki/\(page.slug).md"
        )
    }

    /// Wiki 页正文里的条目链接点了去哪；不是 Wiki 页 = nil（条目正文里的同名链接一律不响应）
    private var pageItemLink: ((String) -> Void)? {
        guard previewPage != nil else { return nil }
        return pageLinkHandlers?.openItem ?? { library.revealItem(id: $0) }
    }

    private var pageWikiLink: ((String) -> Void)? {
        guard previewPage != nil else { return nil }
        return pageLinkHandlers?.openPage ?? { library.openPage(slug: $0) }
    }

    // MARK: 预览

    /// 方向 3（2026-11-26）：规格格 → 字段列表 → 播放区 → 封面 → 其余正文 → 笔记（区块定义见 DetailSpecSections.swift）
    private func previewSection(_ item: WikiItem) -> some View {
        let parsed = ItemBodyFields.parse(item.body)
        let spec = DetailSpecRow.cells(item: item, parsed: parsed)
        // Wiki 页没有「收录」可言，不出规格格
        let showsSpec = previewPage == nil && DetailSpecRow.isWorthShowing(spec)
        // 定价已在规格格里出大字时，字段列表不再重复这一行
        let fields = showsSpec && parsed.pricing != nil ? parsed.fields.filter { $0.label != "定价" } : parsed.fields
        let cover = PreviewSource.forItem(image: localImageURL(for: item), cover: item.cover, page: nil)
        let remainder = parsed.remainder.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: Design.Spacing.xl) {
            if showsSpec {
                DetailSpecRow(cells: spec)
            }
            if fields.isEmpty {
                // 没有字段块的条目（文章 / 老格式）：一句话描述作导语
                if let description = summary(of: item) {
                    leadText(description)
                }
            } else {
                DetailFieldList(fields: fields)
            }
            // 内嵌播放区（US4.1/AC4.2.x 挂点）：非 B 站/番剧/直播等条目自判 hidden 渲染为空，不占位
            VideoPlaybackArea(item: item)

            // 可站内播放的视频，播放区已经带着这张封面（封面 + 播放键），下面不再单独出一张
            // （2026-11-29 用户截图：库里 B 站视频的详情同一张封面出现了两次）
            if let cover, !Self.showsCoverInPlaybackArea(item) {
                DetailCover(source: cover)
                    .id(cover)
            }

            if !item.combo.isEmpty {
                Text("组合：\(item.combo.joined(separator: " · "))")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }

            bodySection(item, remainder: remainder)

            if !item.note.isEmpty {
                noteView(item.note)
            }

            // 反向链接（2026-12-01）：这一条被哪几页 Wiki 引用了
            let referencing = isPreview ? [] : library.pagesReferencing(itemID: item.id)
            if !referencing.isEmpty {
                WikiBacklinksRow(pages: referencing)
            }
        }
    }

    /// 没有选中项。启动时先同步 GitHub 再读盘，最多等 30 秒：这时还不知道有没有条目，出骨架，不叫人去选
    @ViewBuilder
    private var noSelection: some View {
        if library.hasLoaded {
            emptySelection
        } else {
            ArticleSkeletonView(label: "正在加载条目", accessibilityID: "wiki-detail-loading")
                .padding(density.contentPadding)
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder
    private func bodySection(_ item: WikiItem, remainder: String) -> some View {
        if item.body.isEmpty {
            // 没正文且这类页面本来会抓正文的：就地出「重新收集」（2026-11-27 用户追加）；
            // B 站视频页等本来就不抓正文的，仍是一行说明
            if !isPreview, RecollectAction.isAvailable(for: item) {
                RecollectEmptyState(item: item)
            } else {
                Text("（无正文）")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
        } else if !isPreview {
            RefetchableBody(item: item, markdown: remainder) { markdownPage($0, sourceURL: item.url) }
        } else if !remainder.isEmpty {
            markdownPage(remainder, sourceURL: item.url)
        }
    }

    /// 只有这段 Markdown 正文限宽并居中；规格格 / 字段 / 封面与页头一样占满详情栏
    /// （2026-11-26 用户：「我说了只有正文！亮点什么的不要改」）。
    /// 文字区宽 = WebView 宽 − 两侧 quoteHang（CSS body 内缩，引用竖线挂进这段空白），
    /// 所以 WebView 封顶 detailMaxWidth + 2 × quoteHang，外扩回去后文字区正好封顶 detailMaxWidth
    private func markdownPage(_ markdown: String, sourceURL: String?) -> some View {
        MarkdownBodyView(markdown: markdown, sourceURL: sourceURL, onOpenItem: pageItemLink, onOpenWikiPage: pageWikiLink)
            .frame(maxWidth: Design.Metrics.detailMaxWidth + Design.Metrics.quoteHang * 2)
            .padding(.horizontal, -Design.Metrics.quoteHang)
            .frame(maxWidth: .infinity)
    }

    private func noteView(_ note: String) -> some View {
        HStack(alignment: .top, spacing: Design.Spacing.md) {
            Rectangle()
                .fill(Design.Palette.accent.opacity(Design.Metrics.noteGuideOpacity))
                .frame(width: Design.Metrics.noteGuideWidth)
            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text("笔记")
                    .font(Design.Font.detailMeta.weight(.semibold))
                    .foregroundStyle(Design.Palette.inkSecondary)
                Text(note)
                    .font(Design.Font.body)
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("wiki-detail-note")
    }

    /// 这条的视频封面是否已经由播放区显示（可站内播放的视频：封面态 / 播放态 / 不可用态都压着封面）
    private static func showsCoverInPlaybackArea(_ item: WikiItem) -> Bool {
        if case .playable = VideoPlaybackLogic.videoSupport(from: item.url) {
            return true
        }
        return false
    }

    private func localImageURL(for item: WikiItem) -> URL? {
        guard let image = item.image else { return nil }
        return library.root.appending(path: image)
    }

    // MARK: 编辑

    private func editorSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            labeledField("一句话描述") {
                TextField("一句话摘要", text: bound(to: $draft.description), axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(2 ... 4)
            }
            labeledField("标签（逗号分隔）") {
                TextField("swift, 终端", text: bound(to: $draft.tags))
                    .textFieldStyle(.plain)
            }
            labeledField("笔记") {
                TextEditor(text: bound(to: $draft.note))
                    .font(Design.Font.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: Design.Metrics.editorNoteMinHeight, maxHeight: Design.Metrics.editorNoteMaxHeight)
            }
            labeledField("正文（Markdown）") {
                TextEditor(text: bound(to: $draft.body))
                    .font(Design.Font.code)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: Design.Metrics.editorBodyMinHeight)
            }
        }
        .accessibilityIdentifier("wiki-detail-editor")
    }

    private func labeledField(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text(label)
                .font(Design.Font.detailMeta.weight(.semibold))
                .foregroundStyle(Design.Palette.inkSecondary)
            // 与系统搜索框同一质感：灰填充、无描边
            content()
                .padding(Design.Metrics.fieldPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                        .fill(.quaternary)
                )
        }
    }

    // MARK: 编辑状态 → 草稿绑定 + 防抖落盘

    private func load(_ item: WikiItem) {
        loadedID = item.id
        headerCollapsed = false
        isEditing = false
        loadDraft(item)
    }

    private func loadDraft(_ item: WikiItem) {
        draft = ItemDraft(item)
        savedDraft = draft
    }

    private func bound(to state: Binding<String>) -> Binding<String> {
        Binding(
            get: { state.wrappedValue },
            set: { newValue in
                state.wrappedValue = newValue
                scheduleSave()
            }
        )
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            flush()
        }
    }

    private func flush() {
        saveTask?.cancel()
        // 条目已不在库里（删除后选中清空，本视图随之消失并再触发一次 flush；或防抖保存还没到点条目就被删了）：
        // 没有可保存的对象，静默跳过——否则 patch 抛 notFound，弹「保存失败」假错（2026-11-23 用户报）
        // 预览的条目不在库里，没什么可保存；它之后被收进库里时，更不能拿这里的草稿去盖刚收录的那条
        guard !isPreview, let id = loadedID, library.item(id: id) != nil else { return }
        do {
            try library.save(draft, since: savedDraft, id: id)
            savedDraft = draft
        } catch {
            saveErrorText = error.localizedDescription
        }
    }
}

/// 页头星标旁的「在图谱中查看」按钮：点一下跳图谱 Tab 2 并以当前条目为中心展开
private struct DetailGraphButton: View {
    @Environment(WikiLibrary.self) private var library
    let itemID: String

    var body: some View {
        Button {
            library.openInGraph(.item(itemID))
        } label: {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(Design.Font.star)
                .foregroundStyle(Design.Palette.inkTertiary)
                .frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("在图谱中查看关联")
        .accessibilityLabel("在图谱中查看关联")
        .accessibilityIdentifier("wiki-detail-open-graph")
    }
}

// MARK: - 状态（自绘胶囊四段；分段点不掉选中，已标记时旁边给「清除」小图标）

private struct StatusSegmentRow: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    var body: some View {
        HStack(spacing: Design.Spacing.xs) {
            CapsuleSegmentPicker(
                segments: ItemStatus.allCases.map { status in
                    CapsuleSegment(value: status, title: status.title, dot: status.ledColor)
                },
                selection: Binding(
                    get: { item.status },
                    set: {
                        if let status = $0 {
                            _ = try? library.setStatus(id: item.id, status: status)
                        }
                    }
                ),
                identifier: "wiki-status-segments",
                compact: true
            )

            if item.status != nil {
                Button {
                    _ = try? library.setStatus(id: item.id, status: nil)
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .frame(
                            width: Design.Metrics.capsuleSegmentClearHit,
                            height: Design.Metrics.capsuleSegmentClearHit
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("清除状态")
                .accessibilityLabel("清除状态")
                .accessibilityIdentifier("wiki-status-clear")
            }
        }
    }
}

// MARK: - 页头收起判定（顶部 / 中间滞回带 / 越过阈值）

private enum HeaderScrollZone: Equatable {
    case top, between, past

    init(offset: CGFloat) {
        if offset < Design.Metrics.detailHeaderExpandOffset {
            self = .top
        } else if offset > Design.Metrics.detailHeaderCollapseOffset {
            self = .past
        } else {
            self = .between
        }
    }
}

// MARK: - 固定页头（工具栏底 ToolbarBand 从窗口顶一直铺到页头下缘，下缘渐隐）

/// 2026-11-26：页头背后铺与中栏同一条 ToolbarBand（向上越过安全区盖住工具栏），中栏用同结构的 ToolbarBandBar。
private struct PinnedHeaderBar<Bar: View>: ViewModifier {
    @ViewBuilder let bar: () -> Bar

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .safeAreaBar(edge: .top) {
                    bar().background {
                        ToolbarBand(fill: Design.Palette.surfaceDetail).ignoresSafeArea(edges: .top)
                    }
                }
        } else {
            content.safeAreaInset(edge: .top, spacing: 0) {
                bar().background(.bar)
            }
        }
    }
}

// MARK: - 空选态与 meta 行（同文件扩展：主体已到行数上限，内容不变）

extension WikiDetailView {
    private var emptySelection: some View {
        VStack(spacing: Design.Spacing.lg) {
            CuratorMark()
                .frame(width: Design.Metrics.emptyMarkWidth, height: Design.Metrics.emptyMarkHeight)
            Text("选择一条藏品")
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
            VStack(spacing: Design.Spacing.sm) {
                Text("从中间列表选一条，按 ↩ 打开原链接。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                Text("按 ⌘⇧C 收录新的链接或名称。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("选择一条藏品。从中间列表选一条，按回车打开原链接。")
        .accessibilityIdentifier("wiki-detail-empty")
    }

    /// meta 一行、整行贴左（§5.0 P1/P2）：面包屑 · 类型 · 站点 · 日期 [· UP 主 · 时长]；放不下从尾部截断
    private func metaLine(_ item: WikiItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            if let page = previewPage {
                // Wiki 页：面包屑的位置写「Wiki」，类型的位置写引用条数，日期是这页的更新时间
                Text("Wiki")
                    .foregroundStyle(Design.Palette.ink)
                metaSeparator
                Text("引用 \(page.itemRefs.count) 条")
                    .foregroundStyle(Design.Palette.inkTertiary)
                metaSeparator
                Text(page.updated, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .fixedSize()
            } else {
                if isPreview {
                    // 预览（来源目录里还没收藏的条目）：面包屑的位置写它来自哪个目录（此刻的范围），也没有收录日期
                    Text(library.scope.title)
                        .foregroundStyle(Design.Palette.ink)
                } else {
                    BreadcrumbPath(item: item)
                        .layoutPriority(1)
                }
                metaSeparator
                Text(item.type.title)
                    .foregroundStyle(Design.Palette.inkTertiary)
                if let site = detailHost(for: item) ?? item.site {
                    metaSeparator
                    Text(site)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if !isPreview {
                    metaSeparator
                    Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .fixedSize()
                }
                // 视频 meta 段（US5.2）：author/时长独立缺席独立隐藏（AC5.2.1）；
                // 列表模式与网格浮层共用本详情视图，行为天然一致（AC5.2.2）
                ForEach(MetaSegment.metaSegments(item: item), id: \.self) { segment in
                    metaSeparator
                    metaSegmentText(segment)
                }
            }
            Spacer(minLength: 0)
        }
        .font(Design.Font.detailMeta)
        .lineLimit(1)
        .accessibilityIdentifier("wiki-detail-meta")
    }
}
