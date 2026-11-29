import SwiftUI

// MARK: - 栏底（方向 3「索引与规格」：不透明三档分层面）

/// 2026-11-26 用户在三方向里选了方向 3：三栏改成不透明的分层面（侧栏最深、中栏、详情最浅；浅色对应暖白三档），
/// 色值在 `Design.Palette.surfaceSidebar / surfaceList / surfaceDetail`。
/// 取代 11-25 起「三栏都挂系统液态玻璃（NSGlassEffectView）」的做法——那版的探针配方见 git 历史。
///
/// 详情栏底：只铺在最外层一次，里面的内容区不再各自画底。网格模式的详情浮层不铺（浮层自带 .regularMaterial）。
struct DetailBackdrop: View {
    let isFloating: Bool

    var body: some View {
        if isFloating {
            Color.clear
        } else {
            Design.Palette.surfaceDetail
        }
    }
}

// MARK: - 工具栏底（中栏、详情栏同一种结构）

/// 工具栏那一段铺所在栏的底色，下缘 `toolbarBandFade` 高度内渐隐到无——内容滚到工具栏下被盖住，边缘柔和过渡
/// （2026-11-26 用户：「中间栏和详情栏 toolbar 的背景样式不一致，改成详情的样式，有过渡的那种」）。
/// 为什么自画：系统滚动边缘效果按栏各算各的，中栏、详情栏对不齐，颜色也调不了。
struct ToolbarBand: View {
    let fill: Color

    var body: some View {
        let fade = Design.Metrics.toolbarBandFade
        Rectangle()
            .fill(fill)
            .padding(.bottom, -fade)
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: fade)
                }
                .padding(.bottom, -fade)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 只有工具栏、没有页头的栏（中栏、详情空选态）：挂一条 1pt 的空 safeAreaBar，背后铺 ToolbarBand 并向上越过
/// 安全区盖住工具栏——和详情栏页头（PinnedHeaderBar）完全同一种结构，两栏的系统处理才会一致。
///
/// 别关系统滚动边缘效果（scrollEdgeEffectHidden）：关掉后系统退回老式工具栏底（深色渐变 ＋ 一条亮分隔线），
/// 盖在 ToolbarBand 上面；再加 toolbarBackgroundVisibility(.hidden) 也去不掉（2026-11-26 实测两轮）。
struct ToolbarBandBar: ViewModifier {
    let fill: Color

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.safeAreaBar(edge: .top) {
                Color.clear
                    .frame(height: 1)
                    .frame(maxWidth: .infinity)
                    .background {
                        ToolbarBand(fill: fill).ignoresSafeArea(edges: .top)
                    }
                    .accessibilityHidden(true)
            }
        } else {
            content
        }
    }
}
