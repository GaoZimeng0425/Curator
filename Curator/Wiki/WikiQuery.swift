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

    // MARK: 搜索（多词 AND · 字段加权 · 分高在前）

    /// 词命中字段 → 权重与展示名。标题最重（条目本身就是它），正文最轻（README 噪声大头）。
    enum SearchField: String {
        case title
        case tag
        case url
        case description
        case body

        var weight: Int {
            switch self {
            case .title: 100
            case .tag: 60
            case .url: 40
            case .description: 30
            case .body: 10
            }
        }

        var label: String {
            switch self {
            case .title: "标题"
            case .tag: "标签"
            case .url: "链接"
            case .description: "描述"
            case .body: "正文"
            }
        }
    }

    /// query 按空白拆词（小写）；整段 CJK 词组仍是一个词=一个子串。
    static func terms(of query: String) -> [String] {
        query.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    /// 词在条目里命中的最高权重字段；未命中 = nil。
    static func bestField(_ item: WikiItem, term: String) -> SearchField? {
        if item.title.lowercased().contains(term) {
            return .title
        }
        if item.tags.contains(where: { $0.lowercased().contains(term) }) {
            return .tag
        }
        if item.url?.lowercased().contains(term) == true {
            return .url
        }
        if item.description?.lowercased().contains(term) == true {
            return .description
        }
        if item.body.lowercased().contains(term) {
            return .body
        }
        return nil
    }

    /// 多词 AND 加权总分：每词取最高命中字段计分求和；任一词未命中 → nil。
    /// 单词即退化为「子串命中 + 字段权重」，与旧口径兼容。
    static func score(_ item: WikiItem, terms: [String]) -> Int? {
        guard !terms.isEmpty else { return 0 }
        var total = 0
        for term in terms {
            guard let field = bestField(item, term: term) else { return nil }
            total += field.weight
        }
        return total
    }

    /// 是否命中（兼容口径）：所有词都命中。
    static func searchMatches(_ item: WikiItem, query: String) -> Bool {
        let terms = terms(of: query)
        guard !terms.isEmpty else { return true }
        return score(item, terms: terms) != nil
    }

    static func filtered(_ items: [WikiItem], scope: Scope, query: String) -> [WikiItem] {
        func inScope(_ item: WikiItem) -> Bool {
            switch scope {
            case .all: true
            case .starred: item.starred
            case .inbox: item.path.hasPrefix("_inbox/") || item.path == "_inbox"
            case let .directory(dir): directoryMatches(item.path, directory: dir)
            case let .tag(tag): item.tags.contains(tag)
            }
        }
        let scoped = items.filter(inScope)
        let terms = terms(of: query)
        guard !terms.isEmpty else { return scoped }

        // 分高在前；同分保持原序（收录时间倒序）——index 提供稳定锚
        struct Scored {
            let index: Int
            let item: WikiItem
            let score: Int
        }
        var scored: [Scored] = []
        for (index, item) in scoped.enumerated() {
            if let score = score(item, terms: terms) {
                scored.append(Scored(index: index, item: item, score: score))
            }
        }
        scored.sort { lhs, rhs in
            lhs.score != rhs.score ? lhs.score > rhs.score : lhs.index < rhs.index
        }
        return scored.map(\.item)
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

    // MARK: 时间分节（中栏吸顶日期：今天 / 本周 / 本月 / 更早）

    enum TimeBand: String, CaseIterable {
        case today = "今天"
        case week = "本周"
        case month = "本月"
        case earlier = "更早"
    }

    /// 按 created 归入时间节：节序固定，节内保持输入顺序，空节省略。
    /// 先算一次「今天 / 本周 / 本月」的区间再逐条比较——逐条调 Calendar 判同周同月
    /// 对 1000+ 条要 ~30ms，每次点选都会重算一遍（2026-11-14 实测）。
    /// 落在区间之外的（含未来日期）一律「更早」，与原 Calendar.isDate(_:equalTo:toGranularity:) 口径一致。
    static func timeBands(
        _ items: [WikiItem],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [(band: TimeBand, items: [WikiItem])] {
        let intervals: [(TimeBand, DateInterval?)] = [
            (.today, calendar.dateInterval(of: .day, for: now)),
            (.week, calendar.dateInterval(of: .weekOfYear, for: now)),
            (.month, calendar.dateInterval(of: .month, for: now)),
        ]
        var buckets: [TimeBand: [WikiItem]] = [:]
        for item in items {
            let band = intervals.first { _, interval in
                guard let interval else { return false }
                return interval.start <= item.created && item.created < interval.end
            }?.0 ?? .earlier
            buckets[band, default: []].append(item)
        }
        return TimeBand.allCases.compactMap { band in
            buckets[band].map { (band: band, items: $0) }
        }
    }
}
