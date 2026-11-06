import SwiftUI

// MARK: - Curator 品牌 mark（与 AppIcon 同稿的 SwiftUI 复刻）

//
// 三个琥珀胶囊 = 收集/归置的「货架」，冷石墨底。只用形状绘制，无图片依赖；
// 尺寸随 frame 缩放，配不同上下文。

struct CuratorMark: View {
    var body: some View {
        VStack(spacing: 3) {
            Capsule().fill(Design.Palette.accent)
            Capsule().fill(Design.Palette.accent)
            Capsule().fill(Design.Palette.accent)
        }
        .frame(width: 15, height: 12)
        .accessibilityLabel("Curator")
    }
}
