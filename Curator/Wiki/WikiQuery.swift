import Foundation

// MARK: - 查询谓词（纯函数；UI 只消费结果，不各自过滤）

nonisolated enum WikiQuery {
    /// 侧栏 scope：全部 / 星标 / 待整理 / 某目录 / 某标签 / 来源目录（B 站、Dia、GitHub）/ 微信文章。
    /// 来源目录下列表恒为空——它的内容是来源浏览器（SourceBrowserView），不是库里的条目。
    enum Scope: Equatable, Hashable {
        case all
        case starred
        case inbox
        case directory(String)
        case tag(String)
        case source(SourceSection)
        /// Wiki 页（agent 写的综述）——中栏列页、右栏读页，不列条目
        case wiki
        /// 知识图谱（2026-12-02）：两栏骨架（侧栏 | 全宽画布 + 680pt 浮层详情），三 Tab 切换
        case graph
        /// 微信文章（2026-12-02 用户裁决：「增加一个目录, 和 github 同级, weixin 文章」）：列的是库目录「微信文章」
        /// 里的条目；入口钉在侧栏顶部一排、紧跟来源目录，「目录」树里不再重复列它
        case weixin

        /// 展示名：窗口标题与中栏左缘的范围名共用；目录只取最后一段
        var title: String {
            switch self {
            case .all: "全部"
            case .starred: "星标"
            case .inbox: "待整理"
            case let .directory(path): path.split(separator: "/").last.map(String.init) ?? "根目录"
            case let .tag(tag): "#\(tag)"
            case let .source(section): section.title
            case .wiki: "Wiki"
            case .graph: "图谱"
            case .weixin: CaptureRouting.weixinArticleDirectory
            }
        }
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
    static func bestField(_ item: WikiItem, term: SearchTerm) -> SearchField? {
        if term.occurs(in: item.title) {
            return .title
        }
        if item.tags.contains(where: term.occurs(in:)) {
            return .tag
        }
        if let url = item.url, term.occurs(in: url) {
            return .url
        }
        if let description = item.description, term.occurs(in: description) {
            return .description
        }
        if term.occurs(in: item.body) {
            return .body
        }
        return nil
    }

    /// 多词 AND 加权总分：每词取最高命中字段计分求和；任一词未命中 → nil。
    /// 单词即退化为「子串命中 + 字段权重」，与旧口径兼容。
    static func score(_ item: WikiItem, terms: [SearchTerm]) -> Int? {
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
        let terms = terms(of: query).map { SearchTerm($0) }
        guard !terms.isEmpty else { return true }
        return score(item, terms: terms) != nil
    }

    /// 搜全库，在后台线程上跑：MCP 与手机端的搜索走这里，不占界面的主线程
    @concurrent static func search(_ items: [WikiItem], query: String) async -> [WikiItem] {
        filtered(items, scope: .all, query: query)
    }

    static func filtered(_ items: [WikiItem], scope: Scope, query: String) -> [WikiItem] {
        func inScope(_ item: WikiItem) -> Bool {
            switch scope {
            case .all: true
            case .starred: item.starred
            case .inbox: item.path.hasPrefix("_inbox/") || item.path == "_inbox"
            case let .directory(dir): directoryMatches(item.path, directory: dir)
            case let .tag(tag): item.tags.contains(tag)
            case .weixin: directoryMatches(item.path, directory: CaptureRouting.weixinArticleDirectory)
            case .source, .wiki, .graph: false
            }
        }
        let scoped = items.filter(inScope)
        let terms = terms(of: query).map { SearchTerm($0) }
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

    /// 「微信文章」目录里的条数（侧栏顶部那一行的计数；目录不在了就是 0）
    static func weixinCount(_ items: [WikiItem]) -> Int {
        items.filter { directoryMatches($0.path, directory: CaptureRouting.weixinArticleDirectory) }.count
    }

    // MARK: 时间分节（中栏日期分组，「备忘录」同款）

    /// 一个时间分节：近期按相对日（今天 / 昨天 / 过去 7 天 / 过去 30 天），
    /// 再早按月（今年内，如「10月」）、按年（往年，如「2025年」）。
    /// start = 该节覆盖区间的起点，节序按它倒排（越近越前）。
    struct TimeBand: Hashable {
        let title: String
        let start: Date
    }

    /// 中栏索引行的时间（2026-11-26，requirements §5.0 P4）：分节标题已给出日子，这里只补分节标题没说的那一截——
    /// 今天 / 昨天 → 钟点「14:20」；过去 7 天 → 星期「周二」；更早 → 数字月日「11/3」（往年同样只给月日：
    /// 往年条目归在「2025年」分节下，年份由分节标题给出）。时间列只有 40pt（用户定），「11月23日」「2025/11/03」
    /// 都放不进、被截成「11 月…」，所以用数字写法。
    /// 只按日历日比较（与 timeBands 同口径）；未来日期（时钟偏差 / 手填）按今天算。
    static func cardDateLabel(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        if date >= yesterday {
            return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
        if date >= weekAgo {
            let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            let index = ((parts.weekday ?? 1) - 1 + names.count) % names.count
            return names[index]
        }
        return "\(month)/\(day)"
    }

    /// 按 created 归节：节序由近到远，节内保持输入顺序，空节省略。
    /// 2026-11-15 用户：旧四档（今天/本周/本月/更早）太粗——「本周」还随周起始日漂移，
    /// 「更早」无限变大。改为备忘录口径；只按日历日比较，与周起始日无关。
    /// 未来日期（时钟偏差/手填）归「今天」。
    static func timeBands(
        _ items: [WikiItem],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [(band: TimeBand, items: [WikiItem])] {
        let today = calendar.startOfDay(for: now)
        let relative: [(title: String, start: Date)] = [
            ("今天", today),
            ("昨天", calendar.date(byAdding: .day, value: -1, to: today) ?? today),
            ("过去 7 天", calendar.date(byAdding: .day, value: -7, to: today) ?? today),
            ("过去 30 天", calendar.date(byAdding: .day, value: -30, to: today) ?? today),
        ]
        let currentYear = calendar.component(.year, from: now)

        func band(for date: Date) -> TimeBand {
            if let hit = relative.first(where: { date >= $0.start }) {
                return TimeBand(title: hit.title, start: hit.start)
            }
            let year = calendar.component(.year, from: date)
            if year == currentYear, let month = calendar.dateInterval(of: .month, for: date) {
                return TimeBand(title: "\(calendar.component(.month, from: date))月", start: month.start)
            }
            let yearStart = calendar.dateInterval(of: .year, for: date)?.start ?? date
            return TimeBand(title: "\(year)年", start: yearStart)
        }

        var buckets: [TimeBand: [WikiItem]] = [:]
        for item in items {
            buckets[band(for: item.created), default: []].append(item)
        }
        return buckets
            .map { (band: $0.key, items: $0.value) }
            .sorted { $0.band.start > $1.band.start }
    }
}
