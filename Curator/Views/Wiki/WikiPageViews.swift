import SwiftUI

// MARK: - Wiki 范围：中栏列页、右栏读页（2026-12-01 用户裁决，入口叫「Wiki」）

//
// 页是 agent 写的综述（WikiPage.swift 头注）。App 只展示：中栏按更新时间列出全部页，右栏渲染 markdown，
// 页里的 [[条目编号]] 变成可点的条目——点了回到「全部」并选中那一条。

struct WikiPageListView: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        @Bindable var library = library
        Group {
            if library.pages.isEmpty {
                EmptyStateView(
                    symbol: "book.pages",
                    title: "还没有 Wiki 页",
                    reason: "问 agent 一个问题，比如「帮我查一下 agent 记忆库」，它会把答案写成一页存在这里。",
                    hint: "页面存在资料库的 _wiki/ 文件夹里，下次再问直接读。"
                )
                .accessibilityIdentifier("wiki-pages-empty")
            } else {
                List(selection: $library.selectedPageSlug) {
                    ForEach(library.pages) { page in
                        WikiPageRow(page: page)
                            .tag(page.slug)
                    }
                }
                .accessibilityIdentifier("wiki-pages-list")
            }
        }
        .navigationSplitViewColumnWidth(
            min: Design.Metrics.listMinWidth,
            ideal: Design.Metrics.listIdealWidth,
            max: Design.Metrics.listMaxWidth
        )
        .toolbar {
            ToolbarItem(placement: .navigation) {
                ScopeTitleLabel(band: nil)
            }
        }
    }
}

private struct WikiPageRow: View {
    let page: WikiPage

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.xs) {
            Text(page.title)
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
                .lineLimit(1)
            if !page.summary.isEmpty {
                Text(page.summary)
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .lineLimit(2)
            }
            Text(WikiPageViews.metaText(page))
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkTertiary)
        }
        .padding(.vertical, Design.Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wiki-page-row-\(page.slug)")
    }
}

struct WikiPageDetailView: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        Group {
            if let slug = library.selectedPageSlug, let page = library.page(slug: slug) {
                ScrollView {
                    content(page)
                        .padding(.horizontal, Design.Spacing.xl)
                        .padding(.vertical, Design.Spacing.lg)
                }
                .id(page.slug)
            } else {
                EmptyStateView(symbol: "book.pages", title: "选择一页查看", hint: "中间是 agent 写的 Wiki 页。")
                    .accessibilityIdentifier("wiki-page-empty")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Design.Palette.surfaceDetail)
    }

    private func content(_ page: WikiPage) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                Text(page.title)
                    .font(Design.Font.detailTitle)
                    .foregroundStyle(Design.Palette.ink)
                    .textSelection(.enabled)
                Text(WikiPageViews.metaText(page))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                if !page.summary.isEmpty {
                    Text(page.summary)
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
            Divider()
            MarkdownBodyView(
                markdown: WikiPageRender.markdown(page.body) { library.item(id: $0)?.title },
                sourceURL: nil,
                onOpenItem: { library.revealItem(id: $0) }
            )
            // 与条目正文同一个读宽：文字区封顶 detailMaxWidth、居中
            .frame(maxWidth: Design.Metrics.detailMaxWidth + Design.Metrics.quoteHang * 2)
            .padding(.horizontal, -Design.Metrics.quoteHang)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wiki-page-detail")
    }
}

/// 条目详情里的反向链接：这一条出现在哪几页 Wiki 里，点了跳过去
struct WikiBacklinksRow: View {
    @Environment(WikiLibrary.self) private var library
    let pages: [WikiPage]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            Text("出现在 Wiki")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkTertiary)
            ForEach(pages) { page in
                Button(page.title) { library.openPage(slug: page.slug) }
                    .buttonStyle(Design.LinkButtonStyle())
                    .accessibilityIdentifier("wiki-backlink-\(page.slug)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wiki-backlinks")
    }
}

enum WikiPageViews {
    /// 「更新于 12月1日 · 引用 14 条」
    static func metaText(_ page: WikiPage) -> String {
        let day = page.updated.formatted(.dateTime.month(.defaultDigits).day())
        return "更新于 \(day) · 引用 \(page.itemRefs.count) 条"
    }
}
