import AppKit
import SwiftUI

// MARK: - 来源卡片（网格里的一格：预览图 / 标题 / 脚行；多选时左上角出选择圈）

//
// 与库里的网格卡片（WikiGridCard）同一个骨架：封面 / 预览图 / 标题 / 脚行，悬停不变色，只有选中改底。
// 视频的封面与时长来自 B 站列表接口；网址的预览图读页面声明（og:image），抓不到退站点图标。
// Equatable：点选只重算新旧两张卡（与 WikiGridCard 同一手法）。
// 行为：单击 = 选中（详情栏显示）或多选时勾选；双击 = 打开原链接；右键 = 打开 / 拷贝 / 收藏。

struct SourceItemCard: View, Equatable {
    @Environment(\.controlActiveState) private var activeState

    let item: SourceItem
    let isSelected: Bool
    let isPicked: Bool
    let isSelecting: Bool
    let isInLibrary: Bool
    let onTap: () -> Void
    let onOpen: (URL) -> Void
    let onCopy: (URL) -> Void
    let onCollect: () -> Void
    /// 已在库：跳到资料库里那一条
    let onReveal: () -> Void

    @State private var imageLoaded = false

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item
            && lhs.isSelected == rhs.isSelected
            && lhs.isPicked == rhs.isPicked
            && lhs.isSelecting == rhs.isSelecting
            && lhs.isInLibrary == rhs.isInLibrary
    }

    private var pageURL: URL? {
        URL(string: item.url)
    }

    private var previewSource: PreviewSource? {
        PreviewSource.forItem(image: nil, cover: item.cover, page: pageURL)
    }

    /// 脚行的说明：视频是 UP 主，GitHub 仓库是所属账号，网址是域名
    private var footerText: String {
        item.author ?? item.host ?? ""
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.gridCard, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinkPreviewImage(source: previewSource, host: item.host, onLoaded: { imageLoaded = true })
                .overlay(alignment: .bottomTrailing) {
                    DurationBadgeView(durationLabel: item.durationLabel, imageLoaded: imageLoaded)
                        .padding(Design.Metrics.durationBadgeInset)
                }
                .overlay(alignment: .topLeading) {
                    if isSelecting {
                        selectionMark
                            .padding(Design.Spacing.sm)
                    }
                }
            VStack(alignment: .leading, spacing: Design.Metrics.cardInnerSpacing) {
                Text(item.title)
                    .font(Design.Font.cardTitle)
                    .foregroundStyle(Design.Palette.ink)
                    .lineLimit(2, reservesSpace: true)
                if let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(Design.Font.cardSummary)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .lineLimit(2, reservesSpace: true)
                }
                if !item.isVideo {
                    // 收藏夹里的子文件夹 / 标签页所在的 Space / GitHub 仓库的星数与主语言。
                    // 这一行永远留着（没有就空着），同一行卡片才等高
                    Text(item.origin ?? "")
                        .font(Design.Font.cardSummary)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .lineLimit(1, reservesSpace: true)
                }
                footer
            }
            .padding(Design.Spacing.md)
        }
        .background(cardShape.fill(cardFill))
        .clipShape(cardShape)
        .overlay(cardShape.stroke(cardBorder, lineWidth: Design.Metrics.hairlineWidth))
        // 多选时没勾中的压暗一档，勾中的一眼看得出来
        .opacity(isSelecting && !isPicked ? Design.Metrics.sourceUnpickedOpacity : 1)
        .contentShape(cardShape)
        .onChange(of: previewSource) { _, _ in
            imageLoaded = false
        }
        .onTapGesture {
            if NSApp.currentEvent?.clickCount == 2 {
                if let pageURL {
                    onOpen(pageURL)
                }
            } else {
                onTap()
            }
        }
        .contextMenu {
            if let pageURL {
                Button("打开原链接") { onOpen(pageURL) }
                Button("拷贝链接") { onCopy(pageURL) }
            }
            if isInLibrary {
                Button("在资料库中查看") { onReveal() }
            } else {
                Button("收藏") { onCollect() }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(item.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityAction { onTap() }
        .accessibilityIdentifier("source-card-\(item.id)")
    }

    /// 多选的选择圈：压在任意封面上都要看得清（没勾中是白圈，勾中是强调色实心对勾）
    private var selectionMark: some View {
        Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
            .font(.system(size: Design.Metrics.sourceSelectionMarkSize))
            .foregroundStyle(isPicked ? Design.Palette.accent : Design.Palette.sourceSelectionRing)
            .shadow(
                color: .black.opacity(Design.Metrics.sourceSelectionMarkShadow),
                radius: Design.Metrics.sourceSelectionMarkShadowRadius
            )
            .accessibilityHidden(true)
    }

    private var footer: some View {
        HStack(spacing: Design.Spacing.sm) {
            SiteLogoView(host: item.host, size: Design.Metrics.gridFooterLogoSize)
            Text(footerText)
                .font(Design.Font.cardMeta)
                .foregroundStyle(Design.Palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Design.Spacing.xs)
            if isInLibrary {
                Image(systemName: "checkmark.circle.fill")
                    .font(Design.Font.cardMeta)
                    .foregroundStyle(Design.Palette.accent)
                    .accessibilityLabel("已在库")
            }
        }
    }

    private var cardFill: Color {
        if isPicked || isSelected {
            return activeState != .inactive ? Design.Palette.selection : Design.Palette.selectionInactive
        }
        return Design.Palette.raised
    }

    private var cardBorder: Color {
        if isPicked || isSelected {
            return activeState != .inactive ? Design.Palette.accent.opacity(0.5) : Design.Palette.hairlineStrong
        }
        return Design.Palette.hairline
    }

    private var accessibilityValue: String {
        if isSelecting {
            return isPicked ? "已勾选" : "未勾选"
        }
        if isSelected {
            return "已选中"
        }
        return isInLibrary ? "已在库" : ""
    }
}
