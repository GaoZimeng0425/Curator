import SwiftUI

// MARK: - 图谱令牌（尺寸 / 缩放 / 渲染不透明度；颜色与字号沿用 Design.Palette 与 §5.0 P3 既有字阶）

extension Design.Metrics {
    static let graphZoomMin: CGFloat = 0.28
    static let graphZoomMax: CGFloat = 2.6
    static let graphDefaultZoom: CGFloat = 1.0
    /// 「适应视野」的缩放范围：节点以文字为主，缩得太小字就没法读了
    nonisolated static let graphFitZoomMin: CGFloat = 0.75
    nonisolated static let graphFitZoomMax: CGFloat = 1.25
    static let graphHitPadding: CGFloat = 6
    /// 画布点阵底纹的间距
    static let graphBackdropStep: CGFloat = 36
    static let graphEdgeLabelMaxWidth: CGFloat = 160
    static let graphSearchFieldWidth: CGFloat = 180
    static let graphClusterBarHeight: CGFloat = 6
    static let graphClusterBarRadius: CGFloat = 3
    static let graphBottomPillInset: CGFloat = 18
    static let graphBottomPillPaddingH: CGFloat = 14
    static let graphBottomPillPaddingV: CGFloat = 7
    static let graphPickerMaxHeight: CGFloat = 260
    static let graphPickerMaxWidth: CGFloat = 420

    // 节点胶囊（2026-12-02 用户：「节点重点是文字, 而不是数量, 文字应该在也在节点里, 而且比数字大」）
    /// 各档胶囊高度：一级目录 / Wiki 页 / 盲区 → 主题标签 → 条目 → 关联探索的中心条目
    nonisolated static let graphNodeHeightPrimary: CGFloat = 32
    nonisolated static let graphNodeHeightSecondary: CGFloat = 27
    nonisolated static let graphNodeHeightItem: CGFloat = 22
    nonisolated static let graphNodeHeightItemCenter: CGFloat = 26
    /// 名字左内边距 / 数量右内边距 / 名字与数量的间距；条目胶囊没有数量，左右同宽
    nonisolated static let graphNodePaddingLeading: CGFloat = 12
    nonisolated static let graphNodePaddingTrailing: CGFloat = 11
    nonisolated static let graphNodeCountGap: CGFloat = 9
    nonisolated static let graphNodeItemPaddingH: CGFloat = 9
    /// 条目胶囊名字前的目录色点，及它与名字的间距
    nonisolated static let graphNodeDirectoryDot: CGFloat = 6
    nonisolated static let graphNodeDotGap: CGFloat = 7
    /// 布局：两个胶囊之间的最小净空（水平 / 垂直）与「适应视野」四周的留白
    nonisolated static let graphNodeClearanceH: CGFloat = 44
    nonisolated static let graphNodeClearanceV: CGFloat = 26
    nonisolated static let graphViewportMargin: CGFloat = 28
    /// 选中 / 中心节点在胶囊外的那圈光圈，向外扩多少
    nonisolated static let graphNodeHaloInset: CGFloat = 4
}

extension Design.Palette.PairValues {
    static let scopeGraph = Design.Palette.Pair(light: 0x527C77, dark: 0x719A95)
}

extension Design.Palette {
    static let scopeGraph = PairValues.scopeGraph.color
    /// 图谱画布里不活跃元素的压暗不透明度（悬停或选中某个节点时，1 跳邻域外压暗）
    static let graphDimOpacity: Double = 0.16
    /// 普通连线不透明度
    static let graphEdgeOpacity: Double = 0.26
    /// 选中/悬停高亮连线不透明度
    static let graphEdgeHighlightOpacity: Double = 0.78
    /// 节点底色的着色不透明度（底下一层是不透明的栏底色，连线不会透进胶囊）
    static let graphNodeFillOpacity: Double = 0.16
    static let graphNodeActiveFillOpacity: Double = 0.26
    static let graphNodeStrokeWidth: CGFloat = 1.4
    static let graphNodeSelectedStrokeWidth: CGFloat = 2.2
}
