import SwiftUI

// MARK: - 条目列表（三栏 Wiki 中栏）

//
// 纯渲染 + 选择；↑↓ 由 List 原生接管；↩ 打开、⌘F 聚焦搜索（场景层键盘）。
// 排序 = 收录时间倒序（WikiLibrary 保证），不提供排序菜单（收敛）。

struct WikiListView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener
    @FocusState.Binding var searchFocused: Bool
    @State private var pendingDelete: WikiItem?

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            list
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
                    try? library.delete(id: item.id)
                    pendingDelete = nil
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("文件会移入系统废纸篓，可恢复。")
        }
        .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 440)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索 标题 / 正文 / 标签 / 链接", text: Binding(
                get: { library.query },
                set: { library.query = $0 }
            ))
            .textFieldStyle(.plain)
            .focused($searchFocused)
            .accessibilityIdentifier("wiki-search-field")
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var list: some View {
        let items = library.filtered
        return Group {
            if !library.hasLoaded {
                ProgressView("加载资料库…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                emptyState
            } else {
                List(items, selection: Binding(
                    get: { library.selectedID },
                    set: { library.selectedID = $0 }
                )) { item in
                    WikiRowView(item: item)
                        .tag(item.id)
                        .contextMenu { contextMenu(for: item) }
                }
                .listStyle(.plain)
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
                    .foregroundStyle(.secondary)
            } else if case .starred = library.scope {
                Text("还没有星标")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("这里还没有条目")
                    .font(.callout)
                Text("⌘⇧C 收录一条，或让 agent 整理待整理")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("wiki-list-empty")
    }

    @ViewBuilder
    private func contextMenu(for item: WikiItem) -> some View {
        if let url = item.url.flatMap(URL.init(string:)) {
            Button("打开原链接") { linkOpener.open(url) }
            Button("拷贝链接") { linkOpener.copy(url.absoluteString) }
        }
        Button(item.starred ? "取消星标" : "星标") {
            _ = try? library.toggleStar(id: item.id)
        }
        Divider()
        Button("删除", role: .destructive) { pendingDelete = item }
    }
}

// MARK: - 行：星标 + 标题 + 站点/日期

private struct WikiRowView: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    /// 图标用 URL 的 host（og:site_name 可能不是域名，不能拿去抓 favicon）
    private var host: String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                _ = try? library.toggleStar(id: item.id)
            } label: {
                Image(systemName: item.starred ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundStyle(item.starred ? .yellow : .secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
            .accessibilityIdentifier("wiki-row-star")

            SiteLogoView(host: host, size: 18)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                if let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !description.isEmpty
                {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    // 有 logo（favicon 或字母徽标）就不再显示来源地址文本
                    if host == nil, let site = item.site {
                        Text(site)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(item.created, format: .dateTime.month(.twoDigits).day(.twoDigits))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 3)
        .accessibilityIdentifier("wiki-row")
    }
}
