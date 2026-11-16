import AppKit
import SwiftUI

// MARK: - 条目详情（三栏 Wiki 右栏 · 层级重排）

//
// 2026-11-15 原生化：条目动作（打开 / 拷贝 / 编辑 / 删除）进窗口工具栏，由系统绘制；
// 内容区只留内容——面包屑与 meta（系统字）→ 标题 → 状态（系统分段控件）→ 正文。
// 预览默认渲染 Markdown；编辑经 400ms 防抖落盘（FileStore 原子写），切换/离开前强制 flush。

struct WikiDetailView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density

    @State private var loadedID: String?
    @State private var isEditing = false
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
    @Namespace private var headerSpace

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
        .background(Design.Palette.background)
        // 工具栏右簇：[条目动作组] 在左、[＋收录] 在右——两个独立胶囊，声明序即视觉序；
        // 页头已固定，不再在工具栏补显标题。
        .toolbar {
            // ToolbarSpacer 把相邻条目拆成两个独立胶囊（macOS 26+；老系统回退为同组）
            if let item = library.selection {
                itemActions(item)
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
                .help("打开快捷收录浮层，剪贴板链接自动预填")
                .accessibilityIdentifier("wiki-add-button")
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

    /// 页头固定：标题 / meta / 状态挂在 safeAreaBar 上，正文在其下滚动；
    /// 系统把工具栏的滚动边缘效果延伸到页头下（与中栏分节栏同一手法），不自画分隔线。
    /// 更早系统没有 safeAreaBar：退回 safeAreaInset + 系统栏材质。
    private func content(for item: WikiItem) -> some View {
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
        .background(Design.Palette.background)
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
        .modifier(PinnedHeaderBar {
            // 页头占满整栏、只留固定左右边距（不跟正文的阅读宽度上限走：宽窗口下标题栏不再缩在中间）
            header(item)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, density.contentPadding)
                .padding(.top, Design.Spacing.md)
                .padding(.bottom, Design.Spacing.md)
                .frame(maxWidth: .infinity)
        })
    }

    private func detailHost(for item: WikiItem) -> String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    // MARK: 头部三层

    /// 展开：面包屑 / 标题+星标 / 描述 / 状态+标签；
    /// 收起：面包屑 / 标题·描述·标签+星标。标题始终是同一个视图，只换字号（系统插值）；
    /// 描述与标签用 matchedGeometryEffect 在两处位置间移动；编辑态不收起（保住输入焦点）。
    private func header(_ item: WikiItem) -> some View {
        let compact = headerCollapsed && !isEditing
        return VStack(
            alignment: .leading,
            spacing: compact ? Design.Metrics.detailHeaderSpacingCompact : Design.Metrics.detailHeaderSpacing
        ) {
            metaLine(item)

            HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
                titleView(item, compact: compact)
                    .layoutPriority(2)
                if compact {
                    if let description = summary(of: item) {
                        descriptionText(description, lineLimit: 1)
                    }
                    if !item.tags.isEmpty {
                        tagsText(item)
                    }
                }
                Spacer(minLength: Design.Spacing.sm)
                starButton(item)
            }

            if !compact {
                if !isEditing, let description = summary(of: item) {
                    descriptionText(description, lineLimit: Design.Metrics.detailSubtitleLineLimit)
                }

                HStack(alignment: .center, spacing: Design.Spacing.md) {
                    StatusSegmentRow(item: item)
                        .transition(.opacity)
                    Spacer(minLength: Design.Spacing.sm)
                    if !item.tags.isEmpty {
                        tagsText(item)
                    }
                }
            }
        }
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

    private func descriptionText(_ description: String, lineLimit: Int) -> some View {
        Text(description)
            .font(Design.Font.detailSubtitle)
            .foregroundStyle(Design.Palette.inkSecondary)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .textSelection(.enabled)
            .matchedGeometryEffect(id: "description", in: headerSpace)
            .accessibilityIdentifier("wiki-detail-subtitle")
    }

    private func tagsText(_ item: WikiItem) -> some View {
        Text(item.tags.map { "#\($0)" }.joined(separator: "  "))
            .font(Design.Font.detailMeta)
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

    private func metaLine(_ item: WikiItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            BreadcrumbPath(item: item)
                .layoutPriority(0)
            Spacer(minLength: Design.Spacing.sm)
            HStack(spacing: Design.Spacing.sm) {
                Text(item.type.title)
                    .foregroundStyle(Design.Palette.inkTertiary)
                Text("·")
                    .foregroundStyle(Design.Palette.inkTertiary.opacity(Design.Metrics.metaSeparatorOpacity))
                Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                    .foregroundStyle(Design.Palette.inkSecondary)
                if let site = detailHost(for: item) ?? item.site {
                    Text("·")
                        .foregroundStyle(Design.Palette.inkTertiary.opacity(Design.Metrics.metaSeparatorOpacity))
                    Text(site)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .lineLimit(1)
                }
            }
            .font(Design.Font.detailMeta)
            .layoutPriority(1)
        }
        .accessibilityIdentifier("wiki-detail-meta")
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

    /// 工具栏里的条目动作：系统绘制的图标按钮（Liquid Glass 胶囊），编辑态换成「完成」
    @ToolbarContentBuilder
    private func itemActions(_ item: WikiItem) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if isEditing {
                Button {
                    isEditing = false
                    flush()
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .help("完成编辑")
                .accessibilityIdentifier("wiki-detail-edit-done")
            } else {
                if let url = item.url.flatMap(URL.init(string:)) {
                    Button {
                        linkOpener.open(url)
                    } label: {
                        Label("打开原链接", systemImage: "safari")
                    }
                    .help("打开原链接（↩）")
                    .accessibilityIdentifier("wiki-detail-open")

                    Button {
                        linkOpener.copy(url.absoluteString)
                    } label: {
                        Label("拷贝链接", systemImage: "link")
                    }
                    .help("拷贝链接")
                    .accessibilityIdentifier("wiki-detail-copy")
                }
                Button {
                    isEditing = true
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                .help("编辑标题、描述、标签、笔记与正文")
                .accessibilityIdentifier("wiki-detail-edit-toggle")
            }
            Button(role: .destructive) {
                pendingDelete = item
            } label: {
                Label("移到废纸篓", systemImage: "trash")
            }
            .help("移到废纸篓")
            .accessibilityIdentifier("wiki-detail-delete")
        }
    }
}

// MARK: - 预览 / 编辑（同文件扩展，保持类型体精简）

extension WikiDetailView {
    // MARK: 预览

    private func previewSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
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
        guard let id = loadedID else { return }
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
        .font(Design.Font.detailMeta)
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

// MARK: - 状态（系统分段控件；分段点不掉选中，已标记时旁边给「清除」）

private struct StatusSegmentRow: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    var body: some View {
        HStack(spacing: Design.Spacing.sm) {
            Picker("状态", selection: Binding(
                get: { item.status },
                set: { _ = try? library.setStatus(id: item.id, status: $0) }
            )) {
                ForEach(ItemStatus.allCases, id: \.self) { status in
                    Text(status.title).tag(Optional(status))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("wiki-status-segments")

            if item.status != nil {
                Button("清除") {
                    _ = try? library.setStatus(id: item.id, status: nil)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Design.Palette.inkSecondary)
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
