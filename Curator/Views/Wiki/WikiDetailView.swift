import AppKit
import SwiftUI

// MARK: - 条目详情（三栏 Wiki 右栏 · 层级重排）

//
// 第一层：面包屑 + 时间/站点 mono；第二层：大标题（单行截断）；第三层：动作。
// 打开原链接唯一填充主按钮，拷贝为次按钮，编辑静默，删除只留危险 icon。
// 预览默认渲染 Markdown；编辑经 400ms 防抖落盘（FileStore 原子写），切换/离开前强制 flush。

struct WikiDetailView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density

    @State private var loadedID: String?
    @State private var isEditing = false
    @State private var showStickyTitleBar = false
    @State private var draftTitle = ""
    @State private var draftDescription = ""
    @State private var draftTags = ""
    @State private var draftNote = ""
    @State private var draftBody = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var pendingDelete: WikiItem?
    /// 就地保存失败走系统弹窗（原 toast 的错误分支）
    @State private var saveErrorText: String?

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
        // 工具栏右簇：[标题·目录末段] 在左、[＋收录] 在右——两个独立条目，声明序即视觉序；
        // 标题只在详情大标题滚出视野后出现（showStickyTitleBar 由详情滚动监听驱动）。
        .toolbar {
            // ToolbarSpacer 把相邻条目拆成两个独立胶囊（macOS 26+；老系统回退为同组）
            ToolbarItem(placement: .primaryAction) {
                if showStickyTitleBar, let item = library.selection {
                    HStack(spacing: Design.Spacing.md) {
                        Text(item.title)
                            .font(Design.Font.toolbarItemTitle)
                            .foregroundStyle(Design.Palette.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .layoutPriority(1)
                        Text(directoryLabel(item))
                            .font(Design.Font.monoCaption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    // 对称内距；封顶宽度让超长时走省略号而不是被工具栏硬裁
                    .padding(.horizontal, Design.Spacing.md)
                    .frame(maxWidth: Design.Metrics.toolbarTitleMaxWidth)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("wiki-toolbar-item-title")
                }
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

    private func content(for item: WikiItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.xl) {
                header(item)
                Rectangle()
                    .fill(Design.Palette.hairline)
                    .frame(height: Design.Metrics.hairlineWidth)
                if isEditing {
                    editorSection(item)
                } else {
                    previewSection(item)
                }
            }
            .frame(maxWidth: Design.Metrics.detailMaxWidth, alignment: .leading)
            .padding(density.contentPadding)
            .frame(maxWidth: .infinity)
        }
        .background(Design.Palette.background)
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y > density.contentPadding + 100
        } action: { _, visible in
            showStickyTitleBar = visible
        }
    }

    private func detailHost(for item: WikiItem) -> String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    /// 目录末段（最深一层文件夹）；根目录/无目录回落到条目类型。
    private func directoryLabel(_ item: WikiItem) -> String {
        let directory = (item.path as NSString).deletingLastPathComponent
        if let last = directory.split(separator: "/").last {
            return last == "_inbox" ? "待整理" : String(last)
        }
        return item.type.title
    }

    // MARK: 头部三层

    private func header(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Metrics.detailHeaderSpacing) {
            metaLine(item)

            HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
                if isEditing {
                    TextField("标题", text: bound(to: $draftTitle))
                        .font(Design.Font.detailTitle)
                        .textFieldStyle(.plain)
                        .tint(Design.Palette.accent)
                        .foregroundStyle(Design.Palette.ink)
                        .accessibilityIdentifier("wiki-detail-title-field")
                } else {
                    Text(item.title)
                        .font(Design.Font.detailTitle)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(Design.Metrics.detailTitleLineLimit)
                        .truncationMode(.tail)
                        .textSelection(.enabled)
                }
                Spacer(minLength: Design.Spacing.sm)
                starButton(item)
            }

            StatusSegmentRow(item: item)

            actions(item)
        }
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
            .font(Design.Font.monoCaption)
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

    private func actions(_ item: WikiItem) -> some View {
        HStack(spacing: Design.Spacing.sm) {
            if isEditing {
                Button {
                    isEditing = false
                    flush()
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .buttonStyle(Design.PrimaryButtonStyle())
                .accessibilityIdentifier("wiki-detail-edit-done")
            } else {
                if let url = item.url.flatMap(URL.init(string:)) {
                    Button {
                        linkOpener.open(url)
                    } label: {
                        Label("打开原链接", systemImage: "arrow.up.forward.square")
                    }
                    .buttonStyle(Design.PrimaryButtonStyle())
                    .accessibilityIdentifier("wiki-detail-open")

                    Button {
                        linkOpener.copy(url.absoluteString)
                    } label: {
                        Label("拷贝链接", systemImage: "link")
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                    .accessibilityIdentifier("wiki-detail-copy")
                }
                Spacer(minLength: Design.Spacing.sm)
                Button {
                    isEditing = true
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                .buttonStyle(Design.QuietButtonStyle())
                .accessibilityIdentifier("wiki-detail-edit-toggle")
            }

            if isEditing {
                Spacer(minLength: Design.Spacing.sm)
            }

            deleteButton(item)
        }
    }

    private func deleteButton(_ item: WikiItem) -> some View {
        Button(role: .destructive) {
            pendingDelete = item
        } label: {
            Image(systemName: "trash")
                .frame(width: Design.Metrics.iconButtonSize, height: Design.Metrics.iconButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(Design.DangerIconButtonStyle())
        .help("移到废纸篓")
        .accessibilityLabel("删除条目")
        .accessibilityIdentifier("wiki-detail-delete")
    }
}

// MARK: - 预览 / 编辑（同文件扩展，保持类型体精简）

extension WikiDetailView {
    // MARK: 预览

    private func previewSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !description.isEmpty {
                Text(description)
                    .font(Design.Font.bodyLarge)
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let url = localImageURL(for: item) {
                centeredImage(url)
            }

            if !item.tags.isEmpty {
                Text(item.tags.map { "#\($0)" }.joined(separator: "   "))
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .lineLimit(2)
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
                    .font(Design.Font.micro)
                    .foregroundStyle(Design.Palette.inkTertiary)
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
                .font(Design.Font.micro)
                .foregroundStyle(Design.Palette.inkTertiary)
            content()
                .padding(Design.Metrics.fieldPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                        .fill(Design.Palette.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                        .stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth)
                )
        }
    }

    // MARK: 编辑状态 → 草稿绑定 + 防抖落盘

    private func load(_ item: WikiItem) {
        loadedID = item.id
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

// MARK: - 面包屑（mono；全部/待整理可点，末段琥珀）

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
        .font(Design.Font.monoCaption)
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
        Text("/")
            .foregroundStyle(Design.Palette.inkTertiary.opacity(Design.Metrics.metaSeparatorOpacity))
    }

    private func segmentButton(_ label: String, scope: WikiQuery.Scope, isLast: Bool) -> some View {
        Button {
            library.scope = scope
        } label: {
            Text(label)
                .foregroundStyle(isLast ? Design.Palette.accent : Design.Palette.inkSecondary)
                .padding(.vertical, Design.Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("筛选 \(label)")
        .accessibilityIdentifier("wiki-breadcrumb-\(label)")
    }
}

// MARK: - 状态四段（R2：描边 + 浅色填，无圆点；每段可独立 toggle）

private struct StatusSegmentRow: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    var body: some View {
        HStack(spacing: Design.Spacing.sm) {
            ForEach(ItemStatus.allCases, id: \.self) { status in
                Button {
                    _ = try? library.setStatus(id: item.id, status: item.status == status ? nil : status)
                } label: {
                    Text(status.title)
                        .font(Design.Font.buttonSmall)
                        .foregroundStyle(item.status == status ? tint(for: status) : Design.Palette.inkSecondary)
                        .padding(.horizontal, Design.Metrics.statusSegmentPaddingH)
                        .frame(height: Design.Metrics.statusSegmentHeight)
                        .background(
                            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                                .fill(item.status == status
                                    ? tint(for: status).opacity(Design.Metrics.statusFillOpacity)
                                    : .clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                                .stroke(
                                    item.status == status
                                        ? tint(for: status).opacity(Design.Metrics.statusStrokeOpacity)
                                        : Design.Palette.hairlineStrong,
                                    lineWidth: Design.Metrics.hairlineWidth
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("状态 \(status.title)")
                .accessibilityValue(item.status == status ? "已选中" : "")
                .accessibilityIdentifier("wiki-status-\(status.rawValue)")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("wiki-status-segments")
    }

    private func tint(for status: ItemStatus) -> SwiftUI.Color {
        switch status {
        case .wants: Design.Palette.statusWants
        case .tried: Design.Palette.statusTried
        case .using: Design.Palette.statusUsing
        case .abandoned: Design.Palette.statusAbandoned
        }
    }
}
