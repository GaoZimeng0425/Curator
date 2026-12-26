import SwiftUI

// MARK: - 加载骨架（列表形与网格形共用一套骨架条与呼吸；1.6s 呼吸，reduced-motion 静态）

//
// 2026-12-01 用户：「在点同步的时候, 中心的 Empty 状态应该变为骨架屏」。此前只有中栏列表有骨架，
// 网格加载时是一个转圈、来源目录同步时整栏说明照旧挂着。网格形骨架与真卡片同形（图 1.91:1 / 标题 / 摘要 / 脚行），
// 资料库网格加载与来源目录同步共用。

/// 一根骨架条：压在卡面上用三级字的淡影（不用 raised，那比卡面还暗）
struct SkeletonBar: View {
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
            .fill(Design.Palette.inkTertiary.opacity(Design.Metrics.skeletonBarOpacity))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// 骨架的呼吸：亮暗往复；系统开了「减弱动态效果」就静态
private struct SkeletonBreathing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion ? Design.Metrics.skeletonStaticOpacity : (lit ? Design.Metrics.skeletonLitOpacity : Design.Metrics.skeletonDimOpacity))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Design.Motion.skeleton) { lit = true }
            }
    }
}

extension View {
    func skeletonBreathing() -> some View {
        modifier(SkeletonBreathing())
    }
}

/// 网格形骨架：与网格卡片同一套列宽、间距、四边留白
struct GridSkeletonView: View {
    /// 读屏念的一句话（加载条目 / 同步中）
    var label = "正在加载条目"
    var accessibilityID = "wiki-grid-loading"

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(
                    .adaptive(minimum: Design.Metrics.gridCardMinWidth, maximum: Design.Metrics.gridCardMaxWidth),
                    spacing: Design.Metrics.gridSpacing,
                    alignment: .top
                )],
                alignment: .leading,
                spacing: Design.Metrics.gridSpacing
            ) {
                ForEach(0 ..< Design.Metrics.gridSkeletonCardCount, id: \.self) { _ in
                    SkeletonCard()
                }
            }
            .padding(.horizontal, Design.Metrics.gridPadding)
            .padding(.top, Design.Spacing.sm)
        }
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier(accessibilityID)
    }
}

/// 一张骨架卡：与 WikiGridCard / SourceItemCard 同形
private struct SkeletonCard: View {
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.gridCard, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(.fill.quaternary)
                .aspectRatio(Design.Metrics.gridImageAspect, contentMode: .fit)
            VStack(alignment: .leading, spacing: Design.Metrics.cardInnerSpacing) {
                SkeletonBar(width: nil, height: Design.Metrics.skeletonTitleHeight)
                    .frame(maxWidth: Design.Metrics.skeletonTitleMaxWidth)
                SkeletonBar(width: nil, height: Design.Metrics.skeletonSummaryHeight)
                SkeletonBar(width: Design.Metrics.skeletonMetaMaxWidth / 2, height: Design.Metrics.skeletonMetaHeight)
            }
            .padding(Design.Spacing.md)
        }
        .background(shape.fill(Design.Palette.raised))
        .clipShape(shape)
        .overlay(shape.stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth))
        .skeletonBreathing()
    }
}

/// 文章形骨架：详情页的正文、原文页还没来时占着正文的位置，限宽与居中和真正文一致
/// （2026-12-26 用户：「detail 页面的 loading 不对, 应该是骨架屏」）
struct ArticleSkeletonView: View {
    /// 读屏念的一句话
    let label: String
    let accessibilityID: String

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.xl) {
            ForEach(0 ..< Design.Metrics.skeletonParagraphCount, id: \.self) { _ in
                paragraph
            }
        }
        .frame(maxWidth: Design.Metrics.detailMaxWidth)
        .frame(maxWidth: .infinity)
        .skeletonBreathing()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier(accessibilityID)
    }

    /// 一个小标题、几行满行、末行短一截
    private var paragraph: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            SkeletonBar(width: Design.Metrics.skeletonTitleMaxWidth, height: Design.Metrics.skeletonTitleHeight)
            ForEach(0 ..< Design.Metrics.skeletonParagraphLineCount, id: \.self) { _ in
                SkeletonBar(width: nil, height: Design.Metrics.skeletonSummaryHeight)
            }
            SkeletonBar(width: nil, height: Design.Metrics.skeletonSummaryHeight)
                .padding(.trailing, Design.Metrics.skeletonLastLineInset)
        }
    }
}
