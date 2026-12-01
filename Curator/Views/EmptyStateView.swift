import SwiftUI

// MARK: - 空态（全应用只有这一个骨架：图标 / 标题 / 原因 / 提示 / 按钮）

//
// 2026-12-01 用户问「Empty 页现在是统一的吗?」——当时不是：资料库列表与网格共用 WikiEmptyState，
// 来源目录两处用系统 ContentUnavailableView、待确认面板与列表的读取失败各自手写，一共五种写法。
// 现在都出这一个组件，各处只给文案、图标与按钮。
// 别换回系统 ContentUnavailableView：它在 macOS 上不撑满所在栏（给 2340×1300 只报 400×165），
// 本栏底色只涂中间一块，叠在上面的详情浮层也被它框住（2026-11-29 实测）。

/// 铺满所在栏，内容居中、最宽 `Design.Metrics.emptyMaxWidth`；按钮由调用方给（没有就不出）
struct EmptyStateView<Actions: View>: View {
    @Environment(\.designDensity) private var density

    let symbol: String
    let title: String
    var reason: String?
    var hint: String?
    /// 图标色：默认三级字；错误态给危险色、完成态给状态色
    var symbolColor: Color = Design.Palette.inkTertiary
    /// 原因那一行的颜色：默认二级字；错误态给错误字色
    var reasonColor: Color = Design.Palette.inkSecondary
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: Design.Spacing.lg) {
            Image(systemName: symbol)
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(symbolColor)
            Text(title)
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
                .multilineTextAlignment(.center)
            if reason != nil || hint != nil {
                VStack(spacing: Design.Spacing.sm) {
                    if let reason {
                        Text(reason)
                            .font(Design.Font.caption)
                            .foregroundStyle(reasonColor)
                    }
                    if let hint {
                        Text(hint)
                            .font(Design.Font.caption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            actions()
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
    }
}

extension EmptyStateView where Actions == EmptyView {
    /// 没有按钮的空态
    init(
        symbol: String,
        title: String,
        reason: String? = nil,
        hint: String? = nil,
        symbolColor: Color = Design.Palette.inkTertiary,
        reasonColor: Color = Design.Palette.inkSecondary
    ) {
        self.init(
            symbol: symbol,
            title: title,
            reason: reason,
            hint: hint,
            symbolColor: symbolColor,
            reasonColor: reasonColor,
            actions: { EmptyView() }
        )
    }
}
