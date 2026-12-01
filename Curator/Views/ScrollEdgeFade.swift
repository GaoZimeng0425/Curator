import SwiftUI

// MARK: - 横向滚动的边缘渐隐（2026-12-01 用户：「横向滚动也应该有阴影, 宽度不足的时候, tab 会有滚动」）

//
// 只在那一侧还有内容时才渐隐：滑到最左，左边不淡；滑到最右，右边不淡；放得下、不用滚，两边都不淡。
// 用 mask 做（真透明，不依赖背景色），渐隐宽度 `Design.Metrics.scrollEdgeFadeWidth`。

struct HorizontalScrollEdgeFade: ViewModifier {
    @State private var edges = Edges()

    struct Edges: Equatable {
        /// 左边还有内容（已经往右滑过）
        var leading = false
        /// 右边还有内容
        var trailing = false
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Edges.self) { geometry in
                let offset = geometry.contentOffset.x + geometry.contentInsets.leading
                return Edges(
                    leading: offset > 1,
                    trailing: offset + geometry.containerSize.width < geometry.contentSize.width - 1
                )
            } action: { _, newValue in
                edges = newValue
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.leading ? Design.Metrics.scrollEdgeFadeWidth : 0)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.trailing ? Design.Metrics.scrollEdgeFadeWidth : 0)
                }
                .animation(Design.Motion.toast, value: edges)
            }
    }
}

extension View {
    /// 横向 ScrollView 的左右边缘渐隐（只在那一侧还有内容时出现）
    func horizontalScrollEdgeFade() -> some View {
        modifier(HorizontalScrollEdgeFade())
    }
}
