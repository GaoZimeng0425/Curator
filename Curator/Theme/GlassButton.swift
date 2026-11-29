import SwiftUI

// MARK: - 按钮（Liquid Glass）

//
// 2026-11-29 用户：「button 都应该是叫胶囊形状的，和 tab 一个材质」——按钮一律是胶囊形，材质与标准 tab
// （胶囊分段 CapsuleSegmentPicker）同一种系统 Liquid Glass 玻璃。
// - 形状显式定为胶囊（`.buttonBorderShape(.capsule)`）：系统默认的「自动」在不同容器里会变圆角矩形；
// - 主次不用着色区分：`.glassProminent` 是跟着强调色走的着色玻璃（本机是蓝），和 tab 的透明玻璃不是一个材质。
//   主按钮 = 同一种玻璃胶囊，字重与墨色重一档；次按钮墨色轻一档（同 tab 未选中的段）。
// - 2026-11-28 用户裁决「app 是 liquid glass 风格」仍然有效：旧的自绘按钮样式（琥珀实心 / 描边 / 静默）已删除。
// macOS 15 没有 Liquid Glass，退回系统描边按钮（那里没有玻璃可言，主按钮仍是系统着色款）。

extension Design {
    /// 系统玻璃按钮：`Design.GlassButton("收藏", prominent: true) { … }`
    @MainActor
    struct GlassButton: View {
        let title: LocalizedStringKey
        /// true = 主按钮（同一种玻璃胶囊，字重与墨色重一档）；false = 次按钮
        var prominent = false
        let action: () -> Void

        init(_ title: LocalizedStringKey, prominent: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.prominent = prominent
            self.action = action
        }

        var body: some View {
            Button(action: action) {
                label
            }
            .glassButtonStyle()
        }

        /// 玻璃按钮的墨色写在标签文字上（与 tab 段的墨字同一套）；更早系统用系统描边按钮自己的字色
        @ViewBuilder
        private var label: some View {
            if #available(macOS 26.0, *) {
                Text(title)
                    .fontWeight(prominent ? .semibold : .medium)
                    .foregroundStyle(prominent ? Design.Palette.ink : Design.Palette.inkSecondary)
            } else {
                Text(title)
            }
        }
    }
}

extension View {
    /// 系统玻璃按钮样式（Design.GlassButton 用的同一个，胶囊形）：标签不是纯文字的按钮（如图标按钮）自己套
    @ViewBuilder
    func glassButtonStyle() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
                .buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }
}
