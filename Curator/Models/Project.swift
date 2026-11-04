import Foundation

/// 归并后的项目:一个 key 集合(主链接 + GitHub 别名)+ 若干次收录记录。
/// 长文本字段取"最近一次有该字段的收录",star 取历史最大值。
struct Project: Identifiable, Hashable {
    let keys: Set<String>
    private(set) var entries: [ProjectEntry]
    /// 扫描时一次性预计算的搜索文本(全小写)。搜索是每按键一次的高频路径,
    /// 不能在过滤时现场拼接长文本。
    let searchText: String

    init(keys: Set<String>, entries: [ProjectEntry]) {
        self.keys = keys
        self.entries = entries
        searchText = Self.buildSearchText(entries: entries)
    }

    private static func buildSearchText(entries: [ProjectEntry]) -> String {
        var parts: [String] = []
        for entry in entries {
            parts.append(contentsOf: [
                entry.name, entry.tagline ?? "", entry.oneLiner ?? "",
                entry.summary ?? "", entry.highlights ?? "", entry.whyFollow ?? "",
                entry.tags.joined(separator: " "), entry.primaryURL,
            ])
        }
        return parts.joined(separator: "\n").lowercased()
    }

    /// 规范 key = 所有 key 的字典序最小值,与扫描顺序无关,保证用户状态可稳定挂载。
    var id: String {
        keys.min() ?? "∅"
    }

    var key: String {
        id
    }

    var name: String {
        entries.last?.name ?? key
    }

    var primaryURL: String {
        entries.last?.primaryURL ?? ""
    }

    var githubURL: String? {
        entries.reversed().first(where: { $0.githubURL != nil })?.githubURL
    }

    var websiteURL: String? {
        entries.reversed().first(where: { $0.websiteURL != nil })?.websiteURL
    }

    var tagline: String? {
        entries.reversed().first(where: { $0.tagline != nil })?.tagline
    }

    var oneLiner: String? {
        entries.reversed().first(where: { $0.oneLiner != nil })?.oneLiner
    }

    var summary: String? {
        entries.reversed().first(where: { $0.summary != nil })?.summary
    }

    var highlights: String? {
        entries.reversed().first(where: { $0.highlights != nil })?.highlights
    }

    var recentActivity: String? {
        entries.reversed().first(where: { $0.recentActivity != nil })?.recentActivity
    }

    var collectorNote: String? {
        entries.reversed().first(where: { $0.collectorNote != nil })?.collectorNote
    }

    var whyFollow: String? {
        entries.reversed().first(where: { $0.whyFollow != nil })?.whyFollow
    }

    var pricing: String? {
        entries.reversed().first(where: { $0.pricing != nil })?.pricing
    }

    var votes: Int? {
        entries.compactMap(\.votes).max()
    }

    var starValue: Double? {
        entries.compactMap(\.starValue).max()
    }

    var starDisplay: String? {
        entries.reversed().first(where: { $0.starDisplay != nil })?.starDisplay
    }

    var lastUpdated: String? {
        entries.reversed().first(where: { $0.lastUpdated != nil })?.lastUpdated
    }

    var firstCollected: Date? {
        entries.compactMap(\.collectedDate).min()
    }

    var latestCollected: Date? {
        entries.compactMap(\.collectedDate).max()
    }

    var sources: [Source] {
        var seen: Set<Source> = []
        return entries.compactMap { seen.insert($0.source).inserted ? $0.source : nil }
    }

    /// 标签按首次出现顺序合并去重。
    var tags: [String] {
        var seen: Set<String> = []
        return entries.flatMap(\.tags).filter { seen.insert($0).inserted }
    }
}

/// 把全部条目按"主链接 key + GitHub 别名 key"归并成项目。
enum LibraryBuilder {
    static func buildProjects(from entries: [ProjectEntry]) -> [Project] {
        var nodes: [(keys: Set<String>, entries: [ProjectEntry])] = []
        var byKey: [String: Int] = [:]

        for entry in entries {
            let primaryKey = entry.key
            let githubKey = entry.githubURL.map { URLNormalizer.key($0) }

            let existing = byKey[primaryKey] ?? githubKey.flatMap { byKey[$0] }
            if let i = existing {
                nodes[i].entries.append(entry)
                nodes[i].keys.insert(primaryKey)
                if let githubKey {
                    nodes[i].keys.insert(githubKey)
                }
            } else {
                var keys: Set<String> = [primaryKey]
                if let githubKey {
                    keys.insert(githubKey)
                }
                nodes.append((keys, [entry]))
                let i = nodes.count - 1
                byKey[primaryKey] = i
                if let githubKey {
                    byKey[githubKey] = i
                }
            }
        }

        return nodes.map { node in
            let sorted = node.entries.sorted { a, b in
                let da = a.collectedDate ?? .distantPast
                let db = b.collectedDate ?? .distantPast
                if da != db {
                    return da < db
                }
                return a.source.rawValue < b.source.rawValue
            }
            return Project(keys: node.keys, entries: sorted)
        }
    }
}
