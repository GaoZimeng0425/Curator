import Foundation

// MARK: - 查询谓词（纯函数；UI 只消费结果，不各自过滤）

nonisolated enum WikiQuery {
    /// 侧栏 scope：全部 / 星标 / 待整理 / 某目录 / 某标签。
    enum Scope: Equatable, Hashable {
        case all
        case starred
        case inbox
        case directory(String)
        case tag(String)
    }

    /// 目录过滤：条目所在目录 == scope 目录，或位于其子目录。
    static func directoryMatches(_ itemPath: String, directory dir: String) -> Bool {
        let dir = dir.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if dir.isEmpty {
            return true
        }
        let parent = (itemPath as NSString).deletingLastPathComponent
        return parent == dir || parent.hasPrefix(dir + "/")
    }

    /// 搜索：小写子串匹配标题/描述/正文/标签/URL。空查询 = 不限。
    static func searchMatches(_ item: WikiItem, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if item.title.lowercased().contains(q) {
            return true
        }
        if item.description?.lowercased().contains(q) == true {
            return true
        }
        if item.body.lowercased().contains(q) {
            return true
        }
        if item.url?.lowercased().contains(q) == true {
            return true
        }
        if item.tags.contains(where: { $0.lowercased().contains(q) }) {
            return true
        }
        return false
    }

    static func filtered(_ items: [WikiItem], scope: Scope, query: String) -> [WikiItem] {
        items.filter { item in
            let inScope: Bool = switch scope {
            case .all: true
            case .starred: item.starred
            case .inbox: item.path.hasPrefix("_inbox/") || item.path == "_inbox"
            case let .directory(dir): directoryMatches(item.path, directory: dir)
            case let .tag(tag): item.tags.contains(tag)
            }
            return inScope && searchMatches(item, query: query)
        }
    }

    /// 高频标签（侧栏）：按出现次数降序，再按名升序；"全部"入口由 UI 另给。
    static func topTags(_ items: [WikiItem], limit: Int) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for item in items {
            for tag in Set(item.tags) {
                counts[tag, default: 0] += 1
            }
        }
        let sorted = counts
            .map { entry in (tag: entry.key, count: entry.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count {
                    return lhs.count > rhs.count
                }
                return lhs.tag < rhs.tag
            }
        return Array(sorted.prefix(limit))
    }

    static func tagCounts(_ items: [WikiItem]) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for item in items {
            for tag in Set(item.tags) {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { entry in (tag: entry.key, count: entry.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count {
                    return lhs.count > rhs.count
                }
                return lhs.tag < rhs.tag
            }
    }

    static func inboxCount(_ items: [WikiItem]) -> Int {
        items.filter { $0.path.hasPrefix("_inbox/") }.count
    }

    static func starredCount(_ items: [WikiItem]) -> Int {
        items.filter(\.starred).count
    }
}
