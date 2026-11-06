import SwiftUI

// MARK: - 条目列表（三栏 Wiki 中栏 · B 精密暗色 · 卡片式行）

//
// 卡片牌楼式列表：raised 底、圆角、1px 描边；选中 = 淡琥珀满行铺色 + 琥珀描边
// （全场统一的 selection 语法，无左右指示条）。不走 List——自绘 LazyVStack，
// 彻底绕开系统蓝色选择高亮；↑↓ 键盘为自管理（library.moveSelection）。

struct WikiListView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener
    @FocusState.Binding var searchFocused: Bool
    @State private var pendingDelete: WikiItem?

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Rectangle().fill(Design.Palette.hairline).frame(height: 1)
            list
        }
        .background(Design.Palette.panel)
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
        .navigationSplitViewColumnWidth(
            min: Design.Metrics.listMinWidth,
            ideal: Design.Metrics.listIdealWidth,
            max: Design.Metrics.listMaxWidth
        )
    }

    // MARK: 搜索

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Design.Palette.inkTertiary)
            TextField("搜索 标题 / 正文 / 标签 / 链接", text: Binding(
                get: { library.query },
                set: { library.query = $0 }
            ))
            .textFieldStyle(.plain)
            .tint(Design.Palette.accent)
            .focused($searchFocused)
            .foregroundStyle(Design.Palette.ink)
            .accessibilityIdentifier("wiki-search-field")
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .fill(Design.Palette.raised)
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                        .stroke(Design.Palette.hairlineStrong, lineWidth: 1)
                )
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
    }

    // MARK: 列表

    private var list: some View {
        let items = library.filtered
        return Group {
            if !library.hasLoaded {
                ProgressView("加载资料库…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                emptyState
            } else {
                List(items, id: \.id) { item in
                    WikiItemCard(
                        item: item,
                        onOpen: { url in linkOpener.open(url) },
                        onToggleStar: { _ = try? library.toggleStar(id: item.id) },
                        onSelect: { library.selectedID = item.id },
                        onDelete: { pendingDelete = item }
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                    .tag(item.id)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .accessibilityIdentifier("wiki-item-list")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            if !library.query.isEmpty {
                Text("无匹配：《\(library.query)》")
                    .font(.callout)
                Button("清除搜索") { library.query = "" }
                    .buttonStyle(.link)
            } else if case .inbox = library.scope {
                Text("待整理已清空")
                    .font(.callout)
                Text("⌘⇧C 收录一条新的")
                    .font(.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
            } else if case .starred = library.scope {
                Text("还没有星标")
                    .font(.callout)
                    .foregroundStyle(Design.Palette.inkSecondary)
            } else {
                Text("这里还没有条目")
                    .font(.callout)
                Text("⌘⇧C 收录一条，或让 agent 整理待整理")
                    .font(.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("wiki-list-empty")
    }
}

// MARK: - 卡片行

private struct WikiItemCard: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density
    @State private var hovering = false

    let item: WikiItem
    let onOpen: (URL) -> Void
    let onToggleStar: () -> Void
    let onSelect: () -> Void
    let onDelete: () -> Void

    private var selected: Bool {
        library.selectedID == item.id
    }

    private var host: String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    private var dirDisplay: (icon: String, text: String, isInbox: Bool) {
        let dir = (item.path as NSString).deletingLastPathComponent
        if dir == "_inbox" {
            return ("tray.and.arrow.down.fill", "待整理", true)
        }
        if dir.isEmpty {
            return ("tray.full", "根目录", false)
        }
        return ("folder", dir, false)
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.starred ? "star.fill" : "star")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(item.starred ? Design.Palette.star : Design.Palette.inkTertiary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
                    .onTapGesture { onToggleStar() }
                    .padding(.top, 1)
                    .accessibilityIdentifier("wiki-row-star")

                SiteLogoView(host: host, size: 22)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Design.Palette.ink)
                            .lineLimit(2)
                            .minimumScaleFactor(0.9)
                        Spacer(minLength: 0)
                        Text(item.created, format: .dateTime.month(.twoDigits).day(.twoDigits))
                            .font(Design.Font.monoCaption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                    }
                    if let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !description.isEmpty
                    {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(Design.Palette.inkSecondary)
                            .lineLimit(1)
                    } else if let site = item.site {
                        Text(site)
                            .font(.caption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                            .lineLimit(1)
                    }

                    // 归属：左 目录（未分类=琥珀），右 #tags（≤2 + “+n”）
                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Image(systemName: dirDisplay.icon)
                                .font(.system(size: 9))
                                .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : Design.Palette.inkTertiary)
                            Text(dirDisplay.text)
                                .font(Design.Font.monoCaption)
                                .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : Design.Palette.inkTertiary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if !item.tags.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(item.tags.prefix(2), id: \.self) { tag in
                                    Text("#\(tag)")
                                        .font(Design.Font.monoCaption)
                                        .foregroundStyle(Design.Palette.inkTertiary)
                                }
                                if item.tags.count > 2 {
                                    Text("+\(item.tags.count - 2)")
                                        .font(Design.Font.monoCaption.weight(.semibold))
                                        .foregroundStyle(Design.Palette.inkSecondary)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Design.Palette.hairline).frame(height: 1)
                    }
                }
            }
            .padding(.horizontal, Design.Metrics.cardHorizontalPadding)
            .padding(.vertical, Design.Metrics.cardVerticalPadding)
            .frame(minHeight: density.listRowMinHeight, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                    .fill(selected ? Design.Palette.selection : (hovering ? Design.Palette.raisedHover : Design.Palette.raised))
                    .overlay(
                        RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                            .stroke(selected ? Design.Palette.selectionBorder : Design.Palette.hairlineStrong, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous))
        .onHover { hovering = $0 }
        .contextMenu {
            if let url = item.url.flatMap(URL.init(string:)) {
                Button("打开原链接") { onOpen(url) }
                Button("拷贝链接") { linkOpener.copy(url.absoluteString) }
            }
            Button(item.starred ? "取消星标" : "星标") { onToggleStar() }
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
        .accessibilityIdentifier("wiki-row")
    }
}
