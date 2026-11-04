import Foundation

// MARK: - 首启卡状态面（C-6 / nfr-design R-03）

/// 首启卡状态语义（detecting/running/passed/discrepancies）——组合根持有、U4 呈现。
/// NFR6 的可访问性/键盘基线**委托 U4 呈现**（nfr-design R-03 裁决）：
/// 本类型只钉状态语义与推导，视图与「接受残余差异」确认动作的可达性由 U4 的
/// MigrationFirstRunCard 落地——本单元不写任何迁移 UI。
/// 为什么独立文件：这是 U4 的对接契约面，与编排器分开放，
/// U4 接线时消费点一眼可见（沿 GallerySeams 的接缝集中模式）。
enum MigrationFirstRunCardState: Equatable {
    case detecting
    case running
    case passed
    case discrepancies

    /// 报告落点推导：孤儿不阻断 → 带 orphanMark 清单的 passed 仍收卡（BR6.3a）。
    static func state(for report: MigrationReport) -> MigrationFirstRunCardState {
        report.verification.passed ? .passed : .discrepancies
    }
}
