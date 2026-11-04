import Foundation
import SwiftData

/// 用户主观状态覆盖层：只按 canonicalKey 弱挂载，永不引用条目对象。
/// 条目删除时 mark 保留，同 key 条目再收录即自动带出状态（BR2.1）。
@Model
final class UserMark {
    @Attribute(.unique) private(set) var canonicalKey: String
    var statusRaw: String?
    var favorite: Bool = false
    var note: String = ""
    /// BR2.2 点开详情即写入的已阅时刻；幂等——已有值不重写。
    var readAt: Date?

    init(canonicalKey: String) {
        self.canonicalKey = canonicalKey
    }

    /// nil = 未定（四态枚举之外的中立位，triageOrder 只影响排序权重，v0.1 语义）。
    var status: ProjectStatus? {
        get { statusRaw.flatMap(ProjectStatus.init(rawValue:)) }
        set { statusRaw = newValue?.rawValue }
    }
}

/// W2 状态/收藏/笔记/已阅写入的单次变更意图——契约 C1 UserMarking 的载荷。
enum UserMarkChange {
    /// nil = 清除状态回到「未定」
    case status(ProjectStatus?)
    case favorite(Bool)
    case note(String)
    /// 点开详情即已阅（幂等，BR2.2）
    case read
}
