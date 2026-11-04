import Foundation

/// 项目生命周期状态。"忽略"不是状态:它只写 triagedAt 把项目移出收件箱。
enum ProjectStatus: String, Codable, CaseIterable, Identifiable, Hashable {
    case wantToTry = "想试"
    case installed = "已装"
    case inUse = "在用"
    case dropped = "放弃"

    var id: String {
        rawValue
    }

    var symbol: String {
        switch self {
        case .wantToTry: "bookmark"
        case .installed: "arrow.down.circle"
        case .inUse: "checkmark.circle"
        case .dropped: "xmark.circle"
        }
    }

    /// 审阅快捷键顺序:⌘1 想试、⌘2 已装、⌘3 放弃(在用只通过 UI 标,避免快捷键过多)。
    static let triageOrder: [ProjectStatus] = [.wantToTry, .installed, .dropped]
}
