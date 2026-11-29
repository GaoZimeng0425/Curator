import SwiftUI

// MARK: - 来源目录的详情（选中那一条：封面 / 标题 / 简介 / 字段 / 收藏·打开）

//
// 2026-11-28 用户：「每个页可以点开详情」。来源条目不是库里的条目，所以不走 WikiDetailView：
// 这里只放来源自己给的东西（标题、简介、封面、UP 主、时长、链接、所在的收藏夹 / Space），不编造。
// 「收藏」= 把这一条收进「待整理」（与多选胶囊同一条路径）；已在库的给「在资料库中查看」。
// 呈现：浮在网格右侧的浮层（与库里网格布局的详情浮层同一个 FloatingDetailPanel，见 WikiSceneView），
// 点卡片即展开、点网格空白或按 Esc 收起；内容不铺底色，透出浮层的系统材质。
// 2026-11-29 用户：「新的两个目录, 应该是 gird 样式, 不是单独的两列加固定详情的三栏布局」——此前是固定详情栏，已改。

struct SourceItemDetailView: View {
    @Environment(SourceBrowser.self) private var browser
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density

    let item: SourceItem
    @State private var imageLoaded = false

    private var pageURL: URL? {
        URL(string: item.url)
    }

    private var previewSource: PreviewSource? {
        PreviewSource.forItem(image: nil, cover: item.cover, page: pageURL)
    }

    private var summary: String? {
        guard let summary = item.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty else {
            return nil
        }
        return summary
    }

    var body: some View {
        let libraryItem = browser.libraryItem(for: item)
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.lg) {
                cover
                VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                    meta
                    Text(item.title)
                        .font(Design.Font.rowTitle)
                        .foregroundStyle(Design.Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let summary {
                    Text(summary)
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .lineSpacing(Design.Metrics.markdownLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                fields
                actions(libraryItem)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(density.contentPadding)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// 视频：封面 + 时长角标；网址：读页面声明的预览图，读不到就不出这一块（不留空框）
    @ViewBuilder
    private var cover: some View {
        let image = LinkPreviewImage(
            source: previewSource,
            host: item.host,
            aspect: item.isVideo ? Design.Metrics.playAreaAspect : Design.Metrics.gridImageAspect,
            logoSize: Design.Metrics.playAreaLogoSize,
            onLoaded: { imageLoaded = true }
        )
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            DurationBadgeView(durationLabel: item.durationLabel, imageLoaded: imageLoaded)
                .padding(Design.Metrics.durationBadgeInset)
        }
        if item.isVideo || imageLoaded {
            image
        } else {
            // 还在找图：占位高度收到 0（组件得留在视图树里才会去读页面）
            image
                .frame(height: 0)
                .clipped()
                .accessibilityHidden(true)
        }
    }

    private var meta: some View {
        Text([item.host, item.isVideo ? "视频" : "网页"].compactMap(\.self).joined(separator: " · "))
            .font(Design.Font.detailMeta)
            .foregroundStyle(Design.Palette.inkTertiary)
            .lineLimit(1)
            .truncationMode(.middle)
            .accessibilityIdentifier("source-detail-meta")
    }

    private var fields: some View {
        var rows: [(label: String, text: String)] = []
        if item.isVideo {
            if let author = item.author, !author.isEmpty {
                rows.append(("UP 主", author))
            }
            if let duration = item.durationLabel {
                rows.append(("时长", duration))
            }
        }
        // 来源标签就是收进来后落的 tag，原样给人看（`B站收藏夹/前端教程`、`书签/Develop/Quick Reference`、`Dia/Work`）
        rows.append(("来源", item.sourceTag))
        if !item.isVideo {
            rows.append(("链接", item.url))
        }
        return VStack(alignment: .leading, spacing: Design.Spacing.md) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.lg) {
                    Text(row.label)
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .frame(width: Design.Metrics.fieldLabelWidth, alignment: .leading)
                    Text(row.text)
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityIdentifier("source-detail-fields")
    }

    private func actions(_ libraryItem: WikiItem?) -> some View {
        VStack(alignment: .leading, spacing: Design.Metrics.detailHeaderGroupSpacing) {
            if let libraryItem {
                HStack(spacing: Design.Spacing.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Design.Palette.accent)
                    Text("已经在资料库里")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkSecondary)
                }
                Design.GlassButton("在资料库中查看") {
                    browser.revealInLibrary(item)
                }
                .accessibilityIdentifier("source-detail-reveal")
            } else {
                Design.GlassButton("收藏", prominent: true) {
                    browser.collect([item])
                }
                .keyboardShortcut(.defaultAction)
                .help("收进「待整理」，之后由 agent 归类")
                .accessibilityIdentifier("source-detail-collect")
            }
            HStack(spacing: Design.Spacing.sm) {
                Design.GlassButton("打开原链接") {
                    if let pageURL {
                        linkOpener.open(pageURL)
                    }
                }
                .disabled(pageURL == nil)
                Design.GlassButton("拷贝链接") {
                    linkOpener.copy(item.url)
                }
                .disabled(pageURL == nil)
            }
        }
        .padding(.top, Design.Spacing.sm)
    }
}
