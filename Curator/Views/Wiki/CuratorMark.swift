import SwiftUI

// MARK: - Curator 品牌 mark（与 AppIcon 同稿的 SwiftUI 复刻）

//
// 三个琥珀胶囊 = 收集/归置的「货架」，冷石墨底。只用形状绘制，无图片依赖；
// 颜色是品牌琥珀（Design.Palette.brand，与 AppIcon 同色），不是强调色——强调色 2026-11-28 起跟随系统。
// 尺寸随调用方 frame 缩放，toolbar 15×12、空态 40×32 共用同一稿。

struct CuratorMark: View {
    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: proxy.size.height * Design.Metrics.markSpacingRatio) {
                Capsule().fill(Design.Palette.brand)
                Capsule().fill(Design.Palette.brand)
                Capsule().fill(Design.Palette.brand)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityLabel("Curator")
    }
}
