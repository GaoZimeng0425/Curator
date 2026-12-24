import SwiftUI

// MARK: - Wiki 范围：中栏列页、右栏读页（2026-12-01 用户裁决，入口叫「Wiki」）

//
// 页是 agent 写的综述（WikiPage.swift 头注）。App 只展示：中栏按更新时间列出全部页，右栏渲染 markdown，
// 页里的 [[条目编号]] 变成可点的条目——点了回到「全部」并选中那一条。

/// 中栏：与资料库中栏同一套样子（2026-12-01 用户：「中间栏不好看」——初版用的是系统 List 默认样式，
/// 与旁边的条目列表不是一套）：本栏底色、工具栏带、左时间列、行间发丝线、选中整行铺琥珀、栏边留白
struct WikiPageListView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        content
            .background(Design.Palette.surfaceList)
            .modifier(ToolbarBandBar(fill: Design.Palette.surfaceList))
            .navigationSplitViewColumnWidth(
                min: Design.Metrics.listMinWidth,
                ideal: Design.Metrics.listIdealWidth,
                max: Design.Metrics.listMaxWidth
            )
            .toolbar {
                if #available(macOS 26.0, *) {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: "\(library.pages.count) 页")
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: "\(library.pages.count) 页")
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if library.pages.isEmpty {
            EmptyStateView(
                symbol: "book.pages",
                title: "还没有 Wiki 页",
                reason: "问 agent 一个问题，比如「帮我查一下 agent 记忆库」，它会把答案写成一页存在这里。",
                hint: "页面存在资料库的 _wiki/ 文件夹里，下次再问直接读。"
            )
            .accessibilityIdentifier("wiki-pages-empty")
        } else {
            List {
                edgeSpacer(Design.Spacing.xs)
                ForEach(library.pages) { page in
                    row(page)
                }
                edgeSpacer(Design.Metrics.listEdgePadding)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .focusEffectDisabled()
            .environment(\.defaultMinListRowHeight, 0)
            .accessibilityIdentifier("wiki-pages-list")
        }
    }

    private func row(_ page: WikiPage) -> some View {
        let selected = library.selectedPageSlug == page.slug
        return WikiPageRow(page: page, isSelected: selected)
            .onTapGesture { library.selectedPageSlug = page.slug }
            .listRowInsets(EdgeInsets(
                top: 0,
                leading: Design.Metrics.listCardLeading,
                bottom: 0,
                trailing: Design.Metrics.listCardTrailing
            ))
            .listRowSeparator(.visible)
            .listRowSeparatorTint(Design.Palette.hairline)
            .listRowBackground(
                selected
                    ? (activeState != .inactive ? Design.Palette.selection : Design.Palette.selectionInactive)
                    : Color.clear
            )
    }

    /// 首行到工具栏、末行到窗口底的留白（List 在 macOS 上不认 contentMargins，只能用占位行）
    private func edgeSpacer(_ height: CGFloat) -> some View {
        Color.clear
            .frame(height: height)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .accessibilityHidden(true)
    }
}

/// 与条目索引行同形：左时间列（更新时间）｜ 标题 · 一句话 · 引用条数
private struct WikiPageRow: View {
    let page: WikiPage
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Design.Spacing.md) {
            Text(WikiQuery.cardDateLabel(page.updated))
                .font(Design.Font.cardMeta)
                .foregroundStyle(isSelected ? Design.Palette.accent : Design.Palette.inkTertiary)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: Design.Metrics.indexTimeWidth, alignment: .leading)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title)
                    .font(Design.Font.cardTitle)
                    .foregroundStyle(Design.Palette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !page.summary.isEmpty {
                    Text(page.summary)
                        .font(Design.Font.cardSummary)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
                Text("引用 \(page.itemRefs.count) 条")
                    .font(Design.Font.cardMeta)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Design.Metrics.indexRowPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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
        .background(DetailBackdrop(isFloating: false))
        .modifier(ToolbarBandBar(fill: Design.Palette.surfaceDetail))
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
            DetailImageScope {
                MarkdownBodyView(
                    markdown: WikiPageRender.markdown(page.body) { library.item(id: $0)?.title },
                    sourceURL: nil,
                    onOpenItem: { library.revealItem(id: $0) }
                )
            }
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
