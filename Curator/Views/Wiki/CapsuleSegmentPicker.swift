import SwiftUI

// MARK: - 胶囊分段（tab / 分段切换的标准件，全应用只有这一个）

//
// 2026-11-29 用户：「我们的 tab 有标准 tab」——项目里的 tab 就是这个胶囊分段：自 2026-11-21 起用在详情页的
// 「状态四段」「正文 | 原文」，安卓端对应的标准件是 `CapsuleSegments`（design/DESIGN-MOBILE.md）。
// 任何地方要 tab 或分段切换一律用它，不拿系统分段控件（`Picker` + `.segmented`）另起一套（requirements §5.7）。
// 此前它是 WikiDetailView.swift 里的 private 类型，名字里没有「tab」，别处搜不到也用不了——同日抽到这里共用。
// 按钮与它同一种材质（系统 Liquid Glass 玻璃、胶囊形，见 Theme/GlassButton.swift）。

/// 胶囊分段的一段：值 / 标题 / 选中段色点
struct CapsuleSegment<Option: Hashable> {
    let value: Option
    let title: String
    var dot: Color?

    init(value: Option, title: String, dot: Color? = nil) {
        self.value = value
        self.title = title
        self.dot = dot
    }
}

/// 选中段滑块在段间滑移；色点只画在选中段（状态四段点 LED 色——LED 只出现在列表行右缘 / 状态分段选中 / 详情卡角，
/// requirements §5.0）。段多到一行放不下时，调用侧把它整条放进横向 ScrollView。
/// macOS 26+：Liquid Glass——每段玻璃底 + glassEffectID 液态形变，槽为弱玻璃；
/// 更早系统：quaternary 槽 + raised 滑块 matchedGeometry 滑移。
/// selection 为 Optional：未标记时无选中段、滑块隐藏（状态四段）；非可选调用侧包一层。
/// Sendable：glassEffectID 的 id 要求（26 SDK）。
struct CapsuleSegmentPicker<Option: Hashable & Sendable>: View {
    let segments: [CapsuleSegment<Option>]
    @Binding var selection: Option?
    var identifier: String
    /// Compact 档（页头收起态）：整体小一号，标题行不被胶囊撑高
    var compact: Bool = false

    @Namespace private var knobSpace
    @State private var hovered: Option?

    private var segmentHeight: CGFloat {
        compact ? Design.Metrics.capsuleSegmentHeightCompact : Design.Metrics.capsuleSegmentHeight
    }

    private var segmentFont: SwiftUI.Font {
        compact ? Design.Font.buttonCompact : Design.Font.buttonSmall
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(segments, id: \.value) { segment in
                segmentButton(segment)
            }
        }
        .padding(compact ? Design.Metrics.capsuleSegmentKnobInsetCompact : Design.Metrics.capsuleSegmentKnobInset)
        .background {
            if #available(macOS 26.0, *) {
                // 槽底压半档（每段选中玻璃是全亮，两层玻璃即系统分段控件的构成）
                Capsule(style: .continuous)
                    .fill(.quaternary)
                    .opacity(0.55)
                    .glassEffect(.regular, in: Capsule(style: .continuous))
            } else {
                Capsule(style: .continuous)
                    .fill(.quaternary)
            }
        }
        .background {
            // 更早系统的独立滑块层（26+ 每段自带玻璃，无独立滑块）
            if #available(macOS 26.0, *) {} else if let selection {
                Capsule(style: .continuous)
                    .fill(Design.Palette.raised)
                    .shadow(
                        color: Design.Palette.segmentKnobShadow,
                        radius: Design.Metrics.segmentKnobShadowRadius,
                        y: Design.Metrics.segmentKnobShadowY
                    )
                    .matchedGeometryEffect(id: selection, in: knobSpace, isSource: false)
            }
        }
        .animation(Design.Motion.capsuleSegment, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func segmentButton(_ segment: CapsuleSegment<Option>) -> some View {
        let isSelected = selection == segment.value
        return Button {
            selection = segment.value
        } label: {
            HStack(spacing: Design.Spacing.xs) {
                if isSelected, let dot = segment.dot {
                    Circle()
                        .fill(dot)
                        .frame(width: Design.Metrics.ledSize, height: Design.Metrics.ledSize)
                }
                Text(segment.title)
                    .font(segmentFont)
                    .foregroundStyle(
                        isSelected || hovered == segment.value
                            ? Design.Palette.ink
                            : Design.Palette.inkSecondary
                    )
            }
            .padding(.horizontal, compact ? Design.Metrics.capsuleSegmentPaddingHCompact : Design.Metrics.capsuleSegmentPaddingH)
            .frame(height: segmentHeight)
            .background(segmentKnob(segment, isSelected: isSelected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in hovered = hovering ? segment.value : nil }
        .accessibilityLabel(segment.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 段底：26+ = 玻璃底 + glassEffectID（选中段的玻璃在段间液态形变滑移）；
    /// 更早 = 几何锚点（供槽底层滑块 matchedGeometry 跟随）
    @ViewBuilder
    private func segmentKnob(_ segment: CapsuleSegment<Option>, isSelected: Bool) -> some View {
        if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular, in: Capsule(style: .continuous))
                .glassEffectID(segment.value, in: knobSpace)
                .opacity(isSelected ? 1 : 0)
        } else {
            Color.clear.matchedGeometryEffect(id: segment.value, in: knobSpace)
        }
    }
}
