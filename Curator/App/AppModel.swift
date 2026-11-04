import Foundation
import Observation

/// 侧栏分区。
enum LibrarySection: Hashable {
    case inbox
    case all
    case favorites
    case recent
    case source(Source)
    case status(ProjectStatus)
    case tag(String)

    var title: String {
        switch self {
        case .inbox: "收件箱"
        case .all: "全部项目"
        case .favorites: "收藏"
        case .recent: "最近 7 天"
        case let .source(s): "\(s.rawValue) 手册"
        case let .status(s): s.rawValue
        case let .tag(t): t
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray"
        case .all: "square.grid.2x2"
        case .favorites: "star"
        case .recent: "clock"
        case .source: "folder"
        case let .status(s): s.symbol
        case .tag: "tag"
        }
    }
}

enum ProjectSortOrder: String, CaseIterable, Identifiable {
    case latest = "按收录时间"
    case popularity = "按热度"
    case name = "按名称"

    var id: String {
        rawValue
    }
} // 查询层:分区/搜索/筛选/排序全在这里,纯函数,可单测。
enum LibraryQuery {
    static let recentDays = 7

    static func inboxCount(_ projects: [Project], states: UserStateStore) -> Int {
        projects.lazy.filter { !states.isTriaged($0.key) }.count
    }

    static func projects(
        section: LibrarySection,
        projects: [Project],
        states: UserStateStore,
        search: String = "",
        tag: String? = nil,
        sort: ProjectSortOrder = .latest
    ) -> [Project] {
        var list = projects.filter { matches(section: section, project: $0, states: states) }
        if let tag {
            list = list.filter { $0.tags.contains(tag) }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter { project in
                project.searchText.contains(query)
                    || (states.state(project.key)?.note.lowercased().contains(query) ?? false)
            }
        }
        return sorted(list, by: sort)
    }

    static func matches(section: LibrarySection, project: Project, states: UserStateStore) -> Bool {
        switch section {
        case .inbox: return !states.isTriaged(project.key)
        case .all: return true
        case .favorites: return states.isFavorite(project.key)
        case .recent:
            guard let latest = project.latestCollected else { return false }
            return latest >= Date.now.addingTimeInterval(-Double(recentDays) * 86400)
        case let .source(s): return project.entries.contains { $0.source == s }
        case let .status(s): return states.status(project.key) == s
        case let .tag(t): return project.tags.contains(t)
        }
    }

    static func tagCounts(_ projects: [Project]) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for p in projects {
            for t in p.tags {
                counts[t, default: 0] += 1
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.tag < $1.tag : $0.count > $1.count }
    }

    private static func sorted(_ list: [Project], by order: ProjectSortOrder) -> [Project] {
        switch order {
        case .latest:
            list.sorted { ($0.latestCollected ?? .distantPast) > ($1.latestCollected ?? .distantPast) }
        case .popularity:
            list.sorted { popularity($0) > popularity($1) }
        case .name:
            list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    /// OSS 用 star,PH 用票数,统一成可比热度。
    private static func popularity(_ p: Project) -> Double {
        p.starValue ?? p.votes.map(Double.init) ?? 0
    }
}

/// 纯 UI 状态。
@Observable
final class AppModel {
    var section: LibrarySection = .inbox {
        didSet { selectedKey = nil }
    }

    var selectedKey: String?
    var searchText = ""
    var tagFilter: String?
    var sortOrder: ProjectSortOrder = .latest

    /// 选中即已阅(邮件契约):点开详情 = 离开收件箱,状态标记是可选的第二步。
    func view(_ key: String, states: UserStateStore) {
        selectedKey = key
        if !states.isTriaged(key) {
            states.markTriaged(key)
        }
    }

    // 审阅动作 triage()（⌘1-4 自动跳条）已随收件箱退役删除（ADR-005）：
    // v5 的 ⌘1-4 只在详情聚焦时设状态（DetailMarkShortcuts），无自动跳转副作用。
}
