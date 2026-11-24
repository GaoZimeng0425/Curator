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
    @State private var draftTitle = ""
    @State private var draftDescription = ""
    @State private var draftTags = ""
    @State private var draftNote = ""
    @State private var draftBody = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var pendingDelete: WikiItem?
    /// 就地保存失败走系统弹窗（原 toast 的错误分支）
    @State private var saveErrorText: String?
    /// 正文滚动后页头收成两行（面包屑 / 标题·描述·标签），回到顶部展开
    @State private var headerCollapsed = false
    /// 正文/原文切换（2026-11-20）：原文 = 隔离 WebView 原样渲染原地址；
    /// 条目切换随 .id(item.id) 整树重建自然归位正文态
    @State private var bodyMode: BodyMode = .markdown
    @Namespace private var headerSpace

    private nonisolated enum BodyMode: Sendable {
        case markdown
        case original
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
            if let item = library.selection {
                content(for: item)
                    .id(item.id)
                    .onAppear { load(item) }
                    .onDisappear { flush() }
            } else {
                emptySelection
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(inFloatingPanel ? Color.clear : Design.Palette.background)
        // 列表模式工具栏右簇：[列表/网格] [条目动作组] [＋收录]——独立胶囊，声明序即视觉序。
        // 网格模式整簇由网格挂（详情在可收起的浮层里，挂在这里会随收起错位 / 残留）。
        .toolbar {
            if showsCaptureButton {
                ToolbarItem(placement: .primaryAction) {
                    LayoutModePicker()
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                if let item = library.selection {
                    ItemActionsToolbar(
                        item: item,
                        isEditing: editingBinding,
                        onOpen: { linkOpener.open($0) },
                        onCopy: { linkOpener.copy($0.absoluteString) },
                        onEdit: { isEditing = true },
                        onDelete: { pendingDelete = $0 }
                    )
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        quickCapture.requestBegin()
                    } label: {
                        Label("收录", systemImage: "plus.circle.fill")
                    }
                    .help("打开快捷收录面板，剪贴板链接自动预填")
                    .accessibilityIdentifier("wiki-add-button")
                }
            }
        }
        // 「完成」可能来自网格工具栏：退出编辑即落盘
        .onChange(of: isEditing) { wasEditing, editing in
            if wasEditing, !editing {
                flush()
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

    // MARK: 空选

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

    // MARK: 内容

    /// 页头固定：标题 / meta / 状态 / 正文·原文切换挂在 safeAreaBar 上，正文在其下滚动；
    /// 系统把工具栏的滚动边缘效果延伸到页头下（与中栏分节栏同一手法），不自画分隔线。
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
        .background(inFloatingPanel ? Color.clear : Design.Palette.background)
        .modifier(PinnedHeaderBar {
            // 页头占满整栏、只留固定左右边距（不跟正文的阅读宽度上限走：宽窗口下标题栏不再缩在中间）；
            // 收起态底距压半档（md→sm），整体高度再收一截
            let compact = headerCollapsed && !isEditing
            header(item, compact: compact)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, density.contentPadding)
                .padding(.top, compact ? Design.Spacing.sm : Design.Spacing.md)
                .padding(.bottom, compact ? Design.Spacing.sm : Design.Spacing.md)
                .frame(maxWidth: .infinity)
        })
    }

    /// 正文/编辑态的滚动内容区（原 content 主体，原文态分出后独立成方法）
    private func markdownScrollContent(_ item: WikiItem) -> some View {
        ScrollView {
            Group {
                if isEditing {
                    editorSection(item)
                } else {
                    previewSection(item)
                }
            }
            .frame(maxWidth: Design.Metrics.detailMaxWidth, alignment: .leading)
            .padding(.horizontal, density.contentPadding)
            .padding(.top, Design.Spacing.lg)
            .padding(.bottom, density.contentPadding)
            .frame(maxWidth: .infinity)
        }
        .background(inFloatingPanel ? Color.clear : Design.Palette.background)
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

    /// 「正文 | 原文」胶囊切换（自绘；原文 = 原样渲染原地址；收起态换 Compact 档）
    private func bodyModePicker(compact: Bool) -> some View {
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
            compact: compact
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

    // MARK: 头部三层

    /// 展开：面包屑 / 标题+星标 / 描述 / 状态·标签·切换（右缘）；
    /// 收起：面包屑 / 标题·描述·标签+切换·星标——文字不删，meta/描述/标签缩到 11pt、
    /// 切换胶囊换 Compact 档。标题始终是同一个视图，只换字号（系统插值）；
    /// 描述 / 标签 / 切换用 matchedGeometryEffect 在两处位置间移动；编辑态不收起（保住输入焦点）。
    private func header(_ item: WikiItem, compact: Bool) -> some View {
        VStack(
            alignment: .leading,
            spacing: compact ? Design.Metrics.detailHeaderSpacingCompact : Design.Metrics.detailHeaderSpacing
        ) {
            metaLine(item, compact: compact)

            HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
                titleView(item, compact: compact)
                    .layoutPriority(2)
                if compact {
                    if let description = summary(of: item) {
                        descriptionText(description, lineLimit: 1, compact: true)
                    }
                    if !item.tags.isEmpty {
                        tagsText(item, compact: true)
                    }
                    if showsBodyMode(item) {
                        headerBodyModePicker(compact: true)
                    }
                }
                Spacer(minLength: Design.Spacing.sm)
                starButton(item)
            }

            if !compact {
                if !isEditing, let description = summary(of: item) {
                    descriptionText(description, lineLimit: Design.Metrics.detailSubtitleLineLimit, compact: false)
                }

                HStack(alignment: .center, spacing: Design.Spacing.md) {
                    StatusSegmentRow(item: item)
                        .transition(.opacity)
                    if !item.tags.isEmpty {
                        tagsText(item, compact: false)
                    }
                    Spacer(minLength: Design.Spacing.sm)
                    if showsBodyMode(item) {
                        headerBodyModePicker(compact: false)
                    }
                }
            }
        }
    }

    /// 页头两处共用的切换实例（展开=标签行右端 / 收起=标题行右缘 Compact 档，matchedGeometry 滑移）
    private func headerBodyModePicker(compact: Bool) -> some View {
        bodyModePicker(compact: compact)
            .matchedGeometryEffect(id: "bodyMode", in: headerSpace)
    }

    /// 切换的呈现条件：非编辑且带 http(s) 直链（原文态的前提）
    private func showsBodyMode(_ item: WikiItem) -> Bool {
        !isEditing && originalURL(for: item) != nil
    }

    @ViewBuilder
    private func titleView(_ item: WikiItem, compact: Bool) -> some View {
        if isEditing {
            TextField("标题", text: bound(to: $draftTitle))
                .font(Design.Font.detailTitle)
                .textFieldStyle(.plain)
                .tint(Design.Palette.accent)
                .foregroundStyle(Design.Palette.ink)
                .accessibilityIdentifier("wiki-detail-title-field")
        } else {
            Text(item.title)
                .font(.system(
                    size: compact ? Design.Font.detailTitleCompactSize : Design.Font.detailTitleSize,
                    weight: .semibold
                ))
                .foregroundStyle(Design.Palette.ink)
                .lineLimit(Design.Metrics.detailTitleLineLimit)
                .truncationMode(.tail)
                .textSelection(.enabled)
        }
    }

    private func descriptionText(_ description: String, lineLimit: Int, compact: Bool) -> some View {
        Text(description)
            .font(compact ? Design.Font.detailMetaCompact : Design.Font.detailSubtitle)
            .foregroundStyle(Design.Palette.inkSecondary)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .textSelection(.enabled)
            .matchedGeometryEffect(id: "description", in: headerSpace)
            .accessibilityIdentifier("wiki-detail-subtitle")
    }

    private func tagsText(_ item: WikiItem, compact: Bool) -> some View {
        Text(item.tags.map { "#\($0)" }.joined(separator: "  "))
            .font(compact ? Design.Font.detailMetaCompact : Design.Font.detailMeta)
            .foregroundStyle(Design.Palette.inkTertiary)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .matchedGeometryEffect(id: "tags", in: headerSpace)
    }

    private func summary(of item: WikiItem) -> String? {
        let text = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private func metaLine(_ item: WikiItem, compact: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            BreadcrumbPath(item: item)
                .layoutPriority(0)
            Spacer(minLength: Design.Spacing.sm)
            HStack(spacing: Design.Spacing.sm) {
                Text(item.type.title)
                    .foregroundStyle(Design.Palette.inkTertiary)
                metaSeparator
                Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                    .foregroundStyle(Design.Palette.inkSecondary)
                if let site = detailHost(for: item) ?? item.site {
                    metaSeparator
                    Text(site)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .lineLimit(1)
                }
                // 视频 meta 段（US5.2）：author/时长独立缺席独立隐藏（AC5.2.1）；
                // 列表模式与网格浮层共用本详情视图，行为天然一致（AC5.2.2）
                ForEach(MetaSegment.metaSegments(item: item), id: \.self) { segment in
                    metaSeparator
                    metaSegmentText(segment)
                }
            }
            .font(compact ? Design.Font.detailMetaCompact : Design.Font.detailMeta)
            .layoutPriority(1)
        }
        .accessibilityIdentifier("wiki-detail-meta")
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
    // MARK: 预览

    private func previewSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            // 内嵌播放区（US4.1/AC4.2.x 挂点）：描述在页头、正文在其下——播放区居两者之间；
            // 非 B 站/番剧/直播等条目自判 hidden 渲染为空（W1 起步三态），不占位
            VideoPlaybackArea(item: item)

            if let url = localImageURL(for: item) {
                centeredImage(url)
            }

            if !item.combo.isEmpty {
                Text("组合：\(item.combo.joined(separator: " · "))")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }

            if item.body.isEmpty {
                Text("（无正文——扩展收录的文章会带正文）")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            } else {
                MarkdownBodyView(markdown: item.body, sourceURL: item.url)
            }

            if !item.note.isEmpty {
                noteView(item.note)
            }
        }
    }

    private func centeredImage(_ url: URL) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            if let nsImage = NSImage(contentsOf: url) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: Design.Metrics.detailImageMaxHeight)
                    .clipShape(RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("条目配图")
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

    private func localImageURL(for item: WikiItem) -> URL? {
        guard let image = item.image else { return nil }
        return library.root.appending(path: image)
    }

    // MARK: 编辑

    private func editorSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            labeledField("一句话描述") {
                TextField("一句话摘要", text: bound(to: $draftDescription), axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(2 ... 4)
            }
            labeledField("标签（逗号分隔）") {
                TextField("swift, 终端", text: bound(to: $draftTags))
                    .textFieldStyle(.plain)
            }
            labeledField("笔记") {
                TextEditor(text: bound(to: $draftNote))
                    .font(Design.Font.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: Design.Metrics.editorNoteMinHeight, maxHeight: Design.Metrics.editorNoteMaxHeight)
            }
            labeledField("正文（Markdown）") {
                TextEditor(text: bound(to: $draftBody))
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
        draftTitle = item.title
        draftDescription = item.description ?? ""
        draftTags = item.tags.joined(separator: ", ")
        draftNote = item.note
        draftBody = item.body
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
        guard let id = loadedID, library.item(id: id) != nil else { return }
        let tags = draftTags
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        do {
            _ = try library.patch(
                id: id,
                title: draftTitle,
                description: .some(draftDescription),
                tags: tags,
                note: draftNote,
                body: draftBody
            )
        } catch {
            saveErrorText = error.localizedDescription
        }
    }
}

// MARK: - 面包屑（系统字、次级灰；各段可点，末段主色；› 分隔）

private struct BreadcrumbPath: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    private var directory: String {
        (item.path as NSString).deletingLastPathComponent
    }

    private var components: [String] {
        directory.split(separator: "/").map(String.init)
    }

    var body: some View {
        HStack(spacing: Design.Spacing.xs) {
            segmentButton("全部", scope: .all, isLast: isRoot || isInbox == false && components.isEmpty)
            if isInbox {
                separator
                segmentButton("待整理", scope: .inbox, isLast: true)
            } else if !components.isEmpty {
                ForEach(Array(components.enumerated()), id: \.offset) { index, component in
                    separator
                    segmentButton(
                        component,
                        scope: .directory(components[...index].joined(separator: "/")),
                        isLast: index == components.count - 1
                    )
                }
            }
        }
        .lineLimit(1)
        .accessibilityIdentifier("wiki-breadcrumb")
    }

    private var isInbox: Bool {
        directory == "_inbox"
    }

    private var isRoot: Bool {
        directory.isEmpty
    }

    private var separator: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Design.Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(Design.Palette.inkTertiary)
    }

    private func segmentButton(_ label: String, scope: WikiQuery.Scope, isLast: Bool) -> some View {
        Button {
            library.scope = scope
        } label: {
            Text(label)
                .foregroundStyle(isLast ? Design.Palette.ink : Design.Palette.inkSecondary)
                .padding(.vertical, Design.Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("筛选 \(label)")
        .accessibilityIdentifier("wiki-breadcrumb-\(label)")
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
                identifier: "wiki-status-segments"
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

// MARK: - 胶囊分段（自绘：玻璃槽 + 浮起滑块 + 墨字，替代系统灰块）

/// 胶囊分段的一段：值 / 标题 / 选中段色点（文件级类型，调用侧可裸名构造）
private struct CapsuleSegment<Option: Hashable> {
    let value: Option
    let title: String
    var dot: Color?

    init(value: Option, title: String, dot: Color? = nil) {
        self.value = value
        self.title = title
        self.dot = dot
    }
}

/// 选中段滑块在段间滑移；色点只画在选中段（状态四段点 LED 色，
/// DESIGN.md「LED 只出现在 列表行右缘/状态分段选中/详情卡角」）。
/// macOS 26+：Liquid Glass——每段玻璃底 + glassEffectID 液态形变，槽为弱玻璃；
/// 更早系统：quaternary 槽 + raised 滑块 matchedGeometry 滑移。
/// selection 为 Optional：未标记时无选中段、滑块隐藏（状态四段）；非可选调用侧包一层。
/// Sendable：glassEffectID 的 id 要求（26 SDK）。
private struct CapsuleSegmentPicker<Option: Hashable & Sendable>: View {
    let segments: [CapsuleSegment<Option>]
    @Binding var selection: Option?
    var identifier: String
    /// Compact 档（页头收起态）：整体小一号，标题行不被胶囊撑高
    var compact: Bool = false

    @Namespace private var knobSpace
    @State private var hovered: Option?

    private var segmentHeight: CGFloat {
        compact ? Design.Metrics.capsuleSegmentHeightCompact : Design.Metrics.capsuleSegmentHeight
    }

    private var segmentFont: SwiftUI.Font {
        compact ? Design.Font.buttonCompact : Design.Font.buttonSmall
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(segments, id: \.value) { segment in
                segmentButton(segment)
            }
        }
        .padding(compact ? Design.Metrics.capsuleSegmentKnobInsetCompact : Design.Metrics.capsuleSegmentKnobInset)
        .background {
            if #available(macOS 26.0, *) {
                // 槽底压半档（每段选中玻璃是全亮，两层玻璃即系统分段控件的构成）
                Capsule(style: .continuous)
                    .fill(.quaternary)
                    .opacity(0.55)
                    .glassEffect(.regular, in: Capsule(style: .continuous))
            } else {
                Capsule(style: .continuous)
                    .fill(.quaternary)
            }
        }
        .background {
            // 更早系统的独立滑块层（26+ 每段自带玻璃，无独立滑块）
            if #available(macOS 26.0, *) {} else if let selection {
                Capsule(style: .continuous)
                    .fill(Design.Palette.raised)
                    .shadow(
                        color: Design.Palette.segmentKnobShadow,
                        radius: Design.Metrics.segmentKnobShadowRadius,
                        y: Design.Metrics.segmentKnobShadowY
                    )
                    .matchedGeometryEffect(id: selection, in: knobSpace, isSource: false)
            }
        }
        .animation(Design.Motion.capsuleSegment, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func segmentButton(_ segment: CapsuleSegment<Option>) -> some View {
        let isSelected = selection == segment.value
        return Button {
            selection = segment.value
        } label: {
            HStack(spacing: Design.Spacing.xs) {
                if isSelected, let dot = segment.dot {
                    Circle()
                        .fill(dot)
                        .frame(width: Design.Metrics.ledSize, height: Design.Metrics.ledSize)
                }
                Text(segment.title)
                    .font(segmentFont)
                    .foregroundStyle(
                        isSelected || hovered == segment.value
                            ? Design.Palette.ink
                            : Design.Palette.inkSecondary
                    )
            }
            .padding(.horizontal, compact ? Design.Metrics.capsuleSegmentPaddingHCompact : Design.Metrics.capsuleSegmentPaddingH)
            .frame(height: segmentHeight)
            .background(segmentKnob(segment, isSelected: isSelected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in hovered = hovering ? segment.value : nil }
        .accessibilityLabel(segment.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 段底：26+ = 玻璃底 + glassEffectID（选中段的玻璃在段间液态形变滑移）；
    /// 更早 = 几何锚点（供槽底层滑块 matchedGeometry 跟随）
    @ViewBuilder
    private func segmentKnob(_ segment: CapsuleSegment<Option>, isSelected: Bool) -> some View {
        if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular, in: Capsule(style: .continuous))
                .glassEffectID(segment.value, in: knobSpace)
                .opacity(isSelected ? 1 : 0)
        } else {
            Color.clear.matchedGeometryEffect(id: segment.value, in: knobSpace)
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

// MARK: - 固定页头（macOS 26+ safeAreaBar：系统滚动边缘效果延伸到页头下，与工具栏一体）

private struct PinnedHeaderBar<Bar: View>: ViewModifier {
    @ViewBuilder let bar: () -> Bar

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.safeAreaBar(edge: .top, content: bar)
        } else {
            content.safeAreaInset(edge: .top, spacing: 0) {
                bar().background(.bar)
            }
        }
    }
}
