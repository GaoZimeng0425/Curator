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
        case .source(let s): "\(s.rawValue) 手册"
        case .status(let s): s.rawValue
        case .tag(let t): t
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray"
        case .all: "square.grid.2x2"
        case .favorites: "star"
        case .recent: "clock"
        case .source: "folder"
        case .status(let s): s.symbol
        case .tag: "tag"
        }
    }
}

enum ProjectSortOrder: String, CaseIterable, Identifiable {
    case latest = "按收录时间"
    case popularity = "按热度"
    case name = "按名称"

    var id: String { rawValue }
}

enum TriageIntent {
    case status(ProjectStatus)
}

/// 查询层:分区/搜索/筛选/排序全在这里,纯函数,可单测。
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
            return latest >= Date.now.addingTimeInterval(-Double(recentDays) * 86_400)
        case .source(let s): return project.entries.contains { $0.source == s }
        case .status(let s): return states.status(project.key) == s
        case .tag(let t): return project.tags.contains(t)
        }
    }

    static func tagCounts(_ projects: [Project]) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for p in projects {
            for t in p.tags { counts[t, default: 0] += 1 }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.tag < $1.tag : $0.count > $1.count }
    }

    /// 收件箱浏览期列表:成员 = 进入时的快照(与是否已读无关!),
    /// 顺序 = 快照序,搜索作用于快照成员。已读/未读由行上实时状态渲染,
    /// 浏览期间点过的行留在列表里,离开再进入才重算。
    /// 注意:绝不能先按未读过滤再交快照——那会让点击当下行就消失。
    static func inboxVisitList(
        snapshot: [String], projects: [Project], states: UserStateStore, search: String = ""
    ) -> [Project] {
        let order = Dictionary(
            snapshot.enumerated().map { ($1, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let members = Set(snapshot)
        var list = projects.filter { members.contains($0.key) }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter {
                $0.searchText.contains(query)
                    || (states.state($0.key)?.note.lowercased().contains(query) ?? false)
            }
        }
        return list.sorted { (order[$0.key] ?? 0) < (order[$1.key] ?? 0) }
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

    /// 审阅动作:写状态后,在收件箱视图自动跳到下一条未审项目。
    func triage(_ intent: TriageIntent, library: LibraryStore, states: UserStateStore) {
        guard let key = selectedKey else { return }
        switch intent {
        case .status(let s): states.setStatus(s, for: key)
        }
        if section == .inbox {
            let remaining = LibraryQuery.projects(
                section: .inbox, projects: library.projects, states: states
            )
            selectedKey = remaining.first?.key
        }
    }
}
