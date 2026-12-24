import SwiftUI

// MARK: - Design 增补：看大图（Views/ImageViewer，requirements §5.7「看大图」）

//
// 单独成文件的理由同 Design+Sources.swift：Design 枚举体量已到 lint 上限，新令牌放扩展。

extension Design.Palette {
    /// 看大图的底：黑，浅深两态同值
    nonisolated static let imageViewerBackdrop = SwiftUI.Color.black
    /// 压在图上的页码 / 图注 / 转圈的底：任意图上都要读得清（与视频时长角标同一档黑）
    nonisolated static let imageViewerScrim = SwiftUI.Color.black.opacity(0.6)
    nonisolated static let imageViewerText = SwiftUI.Color.white
}

extension Design.Metrics {
    /// 图注最多占这么宽、这么多行
    nonisolated static let imageViewerCaptionMaxWidth: CGFloat = 560
    nonisolated static let imageViewerCaptionLineLimit = 2
    /// 翻页时相邻两张之间的缝
    nonisolated static let imageViewerPageGap: CGFloat = 16
    /// 双指横扫多远算翻一页
    nonisolated static let imageViewerSwipeDistance: CGFloat = 60
    /// 没有精确位移的滚轮，一格折成多少点
    nonisolated static let imageViewerWheelStep: CGFloat = 10
}

extension Design.Motion {
    /// 看大图的时长（秒）：从原位放大 / 落回原位 / 直接淡出 / 翻页与双击缩放
    nonisolated static let imageViewerOpenSeconds: Double = 0.3
    nonisolated static let imageViewerCloseSeconds: Double = 0.24
    nonisolated static let imageViewerFadeSeconds: Double = 0.2
    nonisolated static let imageViewerMoveSeconds: Double = 0.28

    /// 看大图统一的缓动：cubic-bezier(.2, 0, 0, 1)
    nonisolated static func imageViewer(_ seconds: Double) -> Animation {
        .timingCurve(0.2, 0, 0, 1, duration: seconds)
    }
}
