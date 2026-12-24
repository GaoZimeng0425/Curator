import SwiftUI

// MARK: - Design 增补：图片加载中 / 失败（Views/Wiki/LoadingImage 与正文图共用，requirements §5.7「图片」）

extension Design.Palette.PairValues {
    /// 图片占位底：比详情底色深一档 / 亮一档，看得出这里有张图（raised 与详情底几乎同色，看上去还是空白）
    nonisolated static let imagePlaceholder = raisedHover
}

extension Design.Metrics {
    /// 晚这么久才出转圈（秒）：从缓存里取图用不了这么久，不会一闪一闪
    nonisolated static let imageSpinnerDelay: TimeInterval = 0.12
    /// 视频封面的转圈与站点图标离正中多远：刚好让开播放键
    nonisolated static let playAreaStatusOffset = playButtonSize / 2 + Design.Spacing.lg + playAreaLogoSize / 2
    /// 正文图的转圈：与系统小号转圈同大
    nonisolated static let bodyImageSpinnerSize: CGFloat = 16
    /// 正文图失败时那行字的画布；图比它窄就只写「重试」
    nonisolated static let bodyImageHintWidth: CGFloat = 180
    nonisolated static let bodyImageHintHeight: CGFloat = 20
    nonisolated static let bodyImageHintFontSize: CGFloat = 12
}
