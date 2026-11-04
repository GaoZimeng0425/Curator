import Foundation

// MARK: - 迁移完成标记（BR6.1 持久化判据）

/// 迁移完成标记：UserDefaults 键 migration.completed.v1（tech-stack T3）。
///
/// 为什么是布尔标记而不是「数据存在性」：md 永不删除（BR6.6）、旧库只读原位保留
/// （BR6.5），迁移成功后「有旧数据」这个条件永远为真——闭环只能由标记承载，
/// 否则每次启动重跑迁移、首启卡每次重现（AC4.1.1）。
/// 为什么不进 SwiftData：避免给新库引入迁移器私表；标记与库内容无关。
struct MigrationState {
    private let defaults: UserDefaults

    static let completedKey = "migration.completed.v1"
    static let completedAtKey = "migration.completedAt.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var completed: Bool {
        defaults.bool(forKey: Self.completedKey)
    }

    /// 置位时刻随标记成对写入——「何时完成」是留档呈报的一部分，拆两个入口会漏配对。
    func markCompleted(now: Date = .now) {
        defaults.set(true, forKey: Self.completedKey)
        defaults.set(now, forKey: Self.completedAtKey)
    }

    var completedAt: Date? {
        defaults.object(forKey: Self.completedAtKey) as? Date
    }
}
