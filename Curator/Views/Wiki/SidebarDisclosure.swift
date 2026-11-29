import SwiftUI

// MARK: - 侧栏的收起展开组件（全应用只有一个：主窗口侧栏在用，别处要折叠列表也用它）

//
// 2026-11-28 用户裁决：「收起展开 list 应该是统一的，应该是 sidebar 里那种，应该是同一个组件」。
// 所以分组标题与树行从 WikiSidebarView 抽到这里；任何地方要折叠列表都放在系统 sidebar List 里用这两个，
// 不另画左侧箭头、不画引导线。
// 2026-11-14 样板：行为与尺寸交给系统 sidebar List（选中胶囊、失焦变灰、↑↓ 键、行高跟随
// 「系统设置 › 外观 › 侧栏图标大小」、悬停不铺色），视觉只在行内容上做取舍：
// - 分组标题自绘（系统折叠箭头比标题字还大，不协调）：标题保持系统分组标题字号，
//   箭头缩到比标题小一档、与树行箭头同尺寸，只在悬停时浮现，且右缘让出滚动条。

/// 折叠箭头（分组标题与树行共用同一尺寸，比正文小一档）
struct SidebarChevron: View {
    let isExpanded: Bool

    var body: some View {
        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
            .font(.system(size: Design.Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(.tertiary)
            .frame(width: Design.Metrics.chevronHitSize, height: Design.Metrics.chevronHitSize)
            .contentShape(Rectangle())
    }
}

/// 分组标题（系统分组标题字号、次级灰加粗；悬停时右侧浮现折叠箭头，整行可点）
struct SidebarSectionHeader: View {
    @State private var hovering = false

    let title: String
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: 0) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: Design.Spacing.xs)
                SidebarChevron(isExpanded: isExpanded)
                    .opacity(hovering ? 1 : 0)
            }
            // 右缘让出滚动条宽度（requirements §5.5 D3「滚动条永远留位」）：叠加式滚动条浮现时不压住箭头
            .padding(.trailing, Design.Metrics.scrollerGutter)
            .padding(.bottom, Design.Metrics.sidebarHeaderBottomGap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(isExpanded ? "已展开" : "已折叠")
        .accessibilityIdentifier("wiki-section-\(title)")
    }
}

/// 可折叠树行：左侧内容按层级缩进，右缘是系统计数角标；有子级时，悬停才在计数左边浮现折叠箭头
/// （位置常驻、可见性随悬停：箭头出现时行内容不跳动）。
/// - 参数 depth: 层级，每级缩进 `treeIndentStep`；count: 右缘计数，nil 不出；name: 供无障碍朗读
struct SidebarTreeRow<Label: View>: View {
    @State private var hovering = false

    let depth: Int
    let count: Int?
    let name: String
    var isExpanded = false
    var hasChildren = false
    var toggle: (() -> Void)?
    @ViewBuilder let label: () -> Label

    var body: some View {
        HStack(spacing: 0) {
            label()
                .padding(.leading, CGFloat(depth) * Design.Metrics.treeIndentStep)
            Spacer(minLength: Design.Spacing.xs)
            if hasChildren {
                Button {
                    toggle?()
                } label: {
                    SidebarChevron(isExpanded: isExpanded)
                }
                .buttonStyle(.borderless)
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
                .accessibilityLabel(isExpanded ? "折叠 \(name)" : "展开 \(name)")
            }
        }
        .modifier(CountBadge(count: count))
        .onHover { hovering = $0 }
    }
}

/// 系统 `.badge` 计数（0 自动隐藏）；没有计数时什么都不加
private struct CountBadge: ViewModifier {
    let count: Int?

    func body(content: Content) -> some View {
        if let count {
            content.badge(count)
        } else {
            content
        }
    }
}
