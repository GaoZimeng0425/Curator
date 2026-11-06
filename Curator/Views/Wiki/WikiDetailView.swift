import SwiftUI

// MARK: - 条目详情（三栏 Wiki 右栏）

//
// 预览（默认渲染 Markdown）↔ 编辑（标题/描述/标签/笔记/正文就地改）。
// 编辑经 400ms 防抖落盘（FileStore 原子写）；切换条目/离开页面前强制 flush。

struct WikiDetailView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(ToastCenter.self) private var toast
    @Environment(\.linkOpener) private var linkOpener

    @State private var loadedID: String?
    @State private var isEditing = false
    @State private var draftTitle = ""
    @State private var draftDescription = ""
    @State private var draftTags = ""
    @State private var draftNote = ""
    @State private var draftBody = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var pendingDelete: WikiItem?

    var body: some View {
        Group {
            if let item = library.selection {
                content(for: item)
                    .id(item.id) // 切条目即重建草稿态
                    .onAppear { load(item) }
            } else {
                emptySelection
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                    toast.show("已移至废纸篓")
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("文件会移入系统废纸篓，可恢复。")
        }
    }

    // MARK: 空选

    private var emptySelection: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.plaintext")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.tertiary)
            Text("选择左侧条目")
                .foregroundStyle(.secondary)
            Text("⌘⇧C 收录一条新的")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .accessibilityIdentifier("wiki-detail-empty")
    }

    // MARK: 内容

    private func content(for item: WikiItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(item)
                if !isEditing, let url = localImageURL(for: item) {
                    localImage(url)
                }
                Divider()
                if isEditing {
                    editorSection(item)
                } else {
                    previewSection(item)
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(Design.Palette.background)
    }

    private func detailHost(for item: WikiItem) -> String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    // MARK: 头部：标题 + 星标 + 动作

    private func header(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.type.title)
                    .font(Design.Font.monoCaption.weight(.semibold))
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Design.Palette.raised, in: Capsule())
                Spacer()
                Button {
                    _ = try? library.toggleStar(id: item.id)
                } label: {
                    Image(systemName: item.starred ? "star.fill" : "star")
                        .foregroundStyle(item.starred ? Design.Palette.star : Design.Palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wiki-detail-star")
            }

            if isEditing {
                TextField("标题", text: bound(to: $draftTitle))
                    .font(.title3.weight(.semibold))
                    .textFieldStyle(.plain)
            } else {
                Text(item.title)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                SiteLogoView(host: detailHost(for: item), size: 15)
                // 有 logo 就不再显示来源地址文本
                if detailHost(for: item) == nil, let site = item.site {
                    Text(site)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                BreadcrumbPath(path: (item.path as NSString).deletingLastPathComponent)
                    .help(item.path)

                StatusSegmentRow(item: item)
            }

            HStack(spacing: 10) {
                if let url = item.url.flatMap(URL.init(string:)) {
                    Button {
                        linkOpener.open(url)
                    } label: {
                        Label("打开原链接", systemImage: "arrow.up.forward.square")
                    }
                    Button {
                        linkOpener.copy(url.absoluteString)
                        toast.show("链接已拷贝")
                    } label: {
                        Label("拷贝链接", systemImage: "link")
                    }
                }
                Spacer()
                Button {
                    isEditing.toggle()
                    if !isEditing {
                        flush()
                    }
                } label: {
                    Label(isEditing ? "完成" : "编辑", systemImage: isEditing ? "checkmark" : "pencil")
                }
                .accessibilityIdentifier("wiki-detail-edit-toggle")
                Button(role: .destructive) {
                    pendingDelete = item
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier("wiki-detail-delete")
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func localImage(_ url: URL) -> some View {
        if let nsImage = NSImage(contentsOf: url) {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 280)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func localImageURL(for item: WikiItem) -> URL? {
        guard let image = item.image else { return nil }
        return library.root.appending(path: image)
    }

    // MARK: 预览

    private func previewSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let description = item.description, !description.isEmpty {
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !item.tags.isEmpty {
                Text(item.tags.map { "#\($0)" }.joined(separator: "  "))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if !item.combo.isEmpty {
                Text("组合：\(item.combo.joined(separator: " · "))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if item.body.isEmpty {
                Text("（无正文——扩展收录的文章会带正文）")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                MarkdownBodyView(markdown: item.body)
            }
            if !item.note.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("笔记")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                    Text(item.note)
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quinary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    // MARK: 编辑

    private func editorSection(_ item: WikiItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            labeledField("一句话描述") {
                TextField("一句话摘要", text: bound(to: $draftDescription), axis: .vertical)
                    .textFieldStyle(.plain)
            }
            labeledField("标签（逗号分隔）") {
                TextField("swift, 终端", text: bound(to: $draftTags))
                    .textFieldStyle(.plain)
            }
            labeledField("笔记") {
                TextEditor(text: bound(to: $draftNote))
                    .font(.callout)
                    .frame(minHeight: 64, maxHeight: 140)
            }
            labeledField("正文（Markdown）") {
                TextEditor(text: bound(to: $draftBody))
                    .font(.callout.monospaced())
                    .frame(minHeight: 240)
            }
        }
        .accessibilityIdentifier("wiki-detail-editor")
    }

    private func labeledField(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
            content()
                .padding(8)
                .background(Design.Palette.panel, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
            toast.show("保存失败：\(error)")
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 面包屑（mono；每段可点导航到对应目录过滤）

private struct BreadcrumbPath: View {
    @Environment(WikiLibrary.self) private var library
    let path: String

    var body: some View {
        HStack(spacing: 2) {
            segmentButton("全部", path: nil)
            ForEach(Array(components.enumerated()), id: \.offset) { index, component in
                Text("/")
                    .foregroundStyle(Design.Palette.inkTertiary.opacity(0.6))
                segmentButton(component, path: components[...index].joined(separator: "/"),
                              isLast: index == components.count - 1)
            }
        }
        .font(Design.Font.monoCaption)
        .lineLimit(1)
    }

    private var components: [String] {
        path.split(separator: "/").map(String.init)
    }

    private func segmentButton(_ label: String, path: String?, isLast: Bool = false) -> some View {
        Button {
            library.scope = path.map(WikiQuery.Scope.directory) ?? .all
        } label: {
            Text(label)
                .foregroundStyle(isLast ? Design.Palette.accent : Design.Palette.inkSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wiki-breadcrumb-\(label)")
    }
}

// MARK: - 状态四段（R2：详情分段；点同段清除）

private struct StatusSegmentRow: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ItemStatus.allCases, id: \.self) { status in
                Button {
                    try? library.setStatus(id: item.id, status: item.status == status ? nil : status)
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(tint(for: status))
                            .frame(width: 6, height: 6)
                        Text(status.title)
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 26)
                    .background(item.status == status ? tint(for: status).opacity(0.18) : .clear)
                    .foregroundStyle(item.status == status ? tint(for: status) : Design.Palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wiki-status-\(status.rawValue)")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
            .stroke(Design.Palette.hairlineStrong, lineWidth: 1))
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
