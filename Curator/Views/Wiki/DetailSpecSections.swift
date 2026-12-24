import SwiftUI

// MARK: - 详情的「规格」区块（方向 3「索引与规格」，2026-11-26 用户三方向里选定）

//
// 版式（自上而下）：页头 → 规格格（票数 · 定价 · 收录）→ 字段列表（字段名悬挂在左）→ 封面 → 其余正文（Markdown）。
// 数据全部来自条目本身（ItemBodyFields 解析正文开头的字段行 + frontmatter），不编造：
// 规格格只放真实存在的格，不足两格（只剩「收录」）整行不出——GitHub / 公众号条目没有这一行。

/// 规格格：一行等分的格子，值大字、注小字，格间与上下各一道发丝线
struct DetailSpecRow: View {
    let cells: [ItemBodyFields.Fact]

    /// 票数（Product Hunt 条目 ~42%）、定价（~9%）有哪格出哪格，再加每条都有的「收录」
    static func cells(item: WikiItem, parsed: ItemBodyFields.Parsed) -> [ItemBodyFields.Fact] {
        var cells = [parsed.votes, parsed.pricing].compactMap(\.self)
        let date = item.created.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits))
        cells.append(ItemBodyFields.Fact(
            label: "收录",
            value: WikiQuery.cardDateLabel(item.created),
            note: "\(date) · \(item.source.title)"
        ))
        return cells
    }

    /// 只剩「收录」一格时不值得占一整行
    static func isWorthShowing(_ cells: [ItemBodyFields.Fact]) -> Bool {
        cells.count >= 2
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                if index > 0 {
                    Rectangle()
                        .fill(Design.Palette.hairline)
                        .frame(width: Design.Metrics.hairlineWidth)
                }
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    Text(cell.label)
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                    Text(cell.value)
                        .font(Design.Font.specValue)
                        .tracking(-0.3)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let note = cell.note {
                        Text(note)
                            .font(Design.Font.caption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .padding(.vertical, Design.Metrics.specCellPadding)
                .padding(.leading, index == 0 ? 0 : Design.Metrics.specCellPadding)
                .padding(.trailing, Design.Metrics.specCellPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { hairline }
        .overlay(alignment: .bottom) { hairline }
        .accessibilityIdentifier("wiki-detail-spec")
    }

    private var hairline: some View {
        Rectangle()
            .fill(Design.Palette.hairline)
            .frame(height: Design.Metrics.hairlineWidth)
    }
}

/// 字段列表：字段名悬挂在左列（三级字），内容在右（正文字号），可选中复制
struct DetailFieldList: View {
    let fields: [ItemBodyFields.Field]

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: Design.Spacing.lg, verticalSpacing: Design.Spacing.lg) {
            ForEach(Array(fields.enumerated()), id: \.offset) { _, field in
                GridRow {
                    Text(field.label)
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .frame(width: Design.Metrics.fieldLabelWidth, alignment: .leading)
                        .padding(.top, Design.Metrics.fieldLabelBaselineNudge)
                    Text(field.text)
                        .font(.system(size: Design.Font.markdownBodySize))
                        .foregroundStyle(Design.Palette.ink)
                        .lineSpacing(Design.Metrics.fieldLineSpacing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityIdentifier("wiki-detail-fields")
    }
}

/// 封面：按原图比例显示——高度封顶 `detailCoverMaxHeight`，宽度随比例、不超过列宽，水平居中；只圆角、不描边
/// （2026-11-26 用户：「图片高度没问题，但是宽度不对，图片应该等比」——上一版铺满列宽再从顶部裁，比例被改了）。
/// 只吃已知地址（本地图 / frontmatter cover），不去抓页面。
/// 加载中按同一套尺寸占位（2026-12-24 用户：「没加载的时候还是空白的」）；断网、超时点一下重试；
/// 地址坏了或不是图就不出这一块，不留空框。
/// 点一下看大图（2026-12-24）：大图另取没缩过的原图，见 Views/ImageViewer。
struct DetailCover: View {
    let source: PreviewSource

    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.detailImages) private var gallery
    @Environment(ImageViewerCenter.self) private var viewer: ImageViewerCenter?

    @State private var phase = ImagePhase.loading

    var body: some View {
        if phase != .unavailable {
            let shape = RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous)
            let aspect = CoverPlacement.aspect(phase: phase, remembered: CoverAspectMemo.shared.aspect(of: source))
            LoadingImage(
                source: source,
                fitting: Self.fitting,
                onPicture: { picture in
                    if let url = picture.url {
                        gallery?.registerCover(url: url, thumbnail: picture.image)
                    }
                },
                onPhase: { phase in
                    self.phase = phase
                    CoverAspectMemo.shared.remember(phase, of: source)
                },
                fallback: { retry in RetryHint(retry: retry) }
            )
            // 出图后不留底：透明的图直接落在详情栏上
            .background(phase.isLoaded ? Color.clear : Design.Palette.imagePlaceholder)
            // 不能只写 .frame(maxHeight:)——滚动区里纵向不限高，图仍按整行宽排开，只是外框被截成 300 高
            // （2026-11-26 用户两次报「边框 100% 宽度」的根因）；宽度封顶后占位也不会撑满整行
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: CoverPlacement.maxWidth(aspect: aspect))
            // 只圆角、不描边（用户：「图片为什么要有外边框」）
            .clipShape(shape)
            .opacity(gallery?.concealsCover == true ? 0 : 1)
            .background(ViewAnchor { gallery?.coverView = $0 })
            .contentShape(shape)
            .pointerStyle(phase.isLoaded && viewer?.isPresented != true ? .zoomIn : nil)
            .onTapGesture(perform: openViewer)
            // 出图后整块是一个「看大图」按钮；没出图时读屏念转圈或重试
            .accessibilityElement(children: phase.isLoaded ? .ignore : .contain)
            .accessibilityLabel(phase.isLoaded ? "封面" : "")
            .accessibilityAddTraits(phase.isLoaded ? .isButton : [])
            .accessibilityAction(named: "看大图", openViewer)
            // 在详情栏里水平居中（2026-11-26 用户：「图片没有居中」）
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("wiki-detail-cover")
        }
    }

    private func openViewer() {
        guard phase.isLoaded, let viewer else { return }
        gallery?.openCover(in: viewer) { linkOpener.open($0) }
    }

    /// 按封顶高度的两倍像素缩图（宽度给足、保持原图比例）
    private static let fitting = CGSize(
        width: Design.Metrics.detailCoverMaxHeight * 4,
        height: Design.Metrics.detailCoverMaxHeight * 2
    )
}
