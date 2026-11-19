import SwiftUI

// MARK: - 时长角标（网格卡封面右下；US5.1）

//
// 显隐判据单一来源 = shouldShow 纯函数（PR5.1）：封面成功 ∧ durationLabel 非 nil
// （等价 duration > 0——0/负在 WikiItem.durationLabel 已折为 nil，呈现层不猜时长）。
// 角标为装饰性（PR5.2/NFR5）：时长文字已在详情 meta 行以文本呈现，a11y 树里隐藏。

/// 纯逻辑命名空间（与视图分离）：契约测试直接钉 shouldShow 矩阵（AC5.1.1/5.1.2）。
nonisolated enum DurationBadge {
    /// 显隐判据（PR5.1，评审 R-02 统一口径）：仅当封面加载成功且时长标签在场时显示；
    /// durationLabel 为 nil（无 duration 或 ≤0，u1 保护）或图未成功 → 一律隐藏。
    static func shouldShow(durationLabel: String?, imageLoaded: Bool) -> Bool {
        durationLabel != nil && imageLoaded
    }
}

/// 黑 60% scrim 胶囊 + 白字（精化线框 M1）；不满足显隐判据时渲染为空。
/// 图源变更时的悬挂防御（评审 N-02）由卡片侧重置 imageLoaded 兜住，本视图只认输入。
struct DurationBadgeView: View {
    let durationLabel: String?
    let imageLoaded: Bool

    var body: some View {
        if let durationLabel, DurationBadge.shouldShow(durationLabel: durationLabel, imageLoaded: imageLoaded) {
            Text(durationLabel)
                .font(Design.Font.cardMeta)
                .foregroundStyle(Design.Palette.durationBadgeForeground)
                .padding(.horizontal, Design.Metrics.durationBadgePaddingH)
                .padding(.vertical, Design.Metrics.durationBadgePaddingV)
                .background(
                    RoundedRectangle(cornerRadius: Design.Radius.durationBadge, style: .continuous)
                        .fill(Design.Palette.durationBadgeScrim)
                )
                // 装饰性重复信息：时长已在详情 meta 行（PR5.2/NFR5）
                .accessibilityHidden(true)
        }
    }
}
