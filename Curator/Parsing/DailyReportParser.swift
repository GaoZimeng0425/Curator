import Foundation

/// 三本日报 markdown → 统一条目。两遍式:
/// 第一遍解析「今日速览」表格;第二遍解析逐项目详情段,字段覆盖表格(更丰富)。
///
/// 兼容两代 macOS 格式与另两源(见 CuratorTests/Fixtures):
/// - 新格式:`## N. [名](链接) — tagline` + 加粗字段 bullet + 标签行
/// - 旧格式:`## N. 名 — tagline`(名字不带链接,URL 在「仓库」字段,无速览表/标签行)
/// - Android:仅速览表,一行一项目
private extension String {
    subscript(_ range: NSRange) -> String? {
        Range(range, in: self).map { String(self[$0]) }
    }
}

enum DailyReportParser {
    static func parse(markdown: String, fileName: String, source: Source) -> [ProjectEntry] {
        let lines = markdown.components(separatedBy: .newlines).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let builders = BuilderIndex(source: source, fileName: fileName)

        // 第一遍:速览表
        var tableColumns: [String: Int]?
        for line in lines {
            guard line.hasPrefix("|") else {
                tableColumns = nil
                continue
            }
            let cells = tableCells(line)
            if let columns = tableColumnMap(cells) {
                tableColumns = columns
                continue
            }
            guard let columns = tableColumns,
                  let nameIdx = columns["name"], nameIdx < cells.count,
                  let link = firstLink(in: cells[nameIdx]) else { continue }
            builders.builder(url: link.url, name: link.label)
                .applyTableRow(cells, columns: columns)
        }

        // 第二遍:详情段
        for section in detailSections(in: lines) {
            var repoURL: String?
            var fields: [(field: String, value: String)] = []
            var tags: [String]?
            for line in section.body where line != "---" && !line.isEmpty {
                if let list = tagsFromLine(line) {
                    tags = list
                    continue
                }
                guard let (field, value) = bulletField(line) else { continue }
                if field == "仓库", repoURL == nil {
                    repoURL = allURLs(in: value).first
                }
                fields.append((field, value))
            }
            guard let url = section.heading.url ?? repoURL else { continue }
            let builder = builders.builder(url: url, name: section.heading.name)
            builder.tagline = section.heading.tagline
            if let tags {
                builder.tags = tags
            }
            for (field, value) in fields {
                builder.apply(field: field, value: value)
            }
        }

        return builders.finish()
    }

    // MARK: 详情段切分

    private struct DetailSection {
        let heading: (name: String, url: String?, tagline: String?)
        let body: [String]
    }

    private static func detailSections(in lines: [String]) -> [DetailSection] {
        var sections: [DetailSection] = []
        var currentHeading: (name: String, url: String?, tagline: String?)?
        var body: [String] = []
        for line in lines {
            guard line.hasPrefix("## ") else {
                if currentHeading != nil {
                    body.append(line)
                }
                continue
            }
            if let heading = currentHeading {
                sections.append(DetailSection(heading: heading, body: body))
            }
            currentHeading = detailHeading(line)
            body = []
        }
        if let heading = currentHeading {
            sections.append(DetailSection(heading: heading, body: body))
        }
        return sections
    }

    /// `## 1. [名](链接) — tagline`(新)或 `## 1. 名 — tagline`(旧,URL 在仓库字段)。
    /// 无链接且无「—」分隔的标题(如「今日速览」)返回 nil。
    private static let legacyHeadingRegex = try! NSRegularExpression(pattern: #"^(.+?)[ ]*[—–][ ]+(.+)$"#)
    private static func detailHeading(_ line: String) -> (name: String, url: String?, tagline: String?)? {
        var rest = String(line.dropFirst("## ".count))
        if let r = rest.range(of: #"^\d+[.、]\s*"#, options: .regularExpression) {
            rest.removeSubrange(r)
        }
        if rest.hasPrefix("["), let anchor = rest.range(of: "](") {
            let name = String(rest[rest.index(after: rest.startIndex) ..< anchor.lowerBound])
            var tail = String(rest[anchor.upperBound...])
            if let paren = tail.firstIndex(of: ")") {
                let url = String(tail[..<paren]).trimmingCharacters(in: .whitespaces)
                tail = String(tail[tail.index(after: paren)...])
                if url.hasPrefix("http") {
                    let tagline = tail.replacingOccurrences(
                        of: #"^\s*[—–-]+\s*"#, with: "", options: .regularExpression
                    ).trimmingCharacters(in: .whitespaces)
                    return (name, url, tagline.isEmpty ? nil : tagline)
                }
            }
        }
        // 分隔容错:"名 — tagline" 与 "名(括注)— tagline"(连字符前无空格)
        guard let m = legacyHeadingRegex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
              let name = rest[m.range(at: 1)]?.trimmingCharacters(in: .whitespaces),
              !name.isEmpty,
              let tagline = rest[m.range(at: 2)]
        else { return nil }
        return (name, nil, tagline.isEmpty ? nil : tagline)
    }

    // MARK: 表格

    private static func tableCells(_ line: String) -> [String] {
        var cells = line.components(separatedBy: "|").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        if cells.first?.isEmpty == true {
            cells.removeFirst()
        }
        if cells.last?.isEmpty == true {
            cells.removeLast()
        }
        return cells
    }

    /// 识别速览表头:必须同时含「应用/产品」和「标签」两列。
    private static func tableColumnMap(_ cells: [String]) -> [String: Int]? {
        guard cells.contains(where: { $0.contains("标签") }),
              cells.contains(where: { $0.contains("应用") || $0.contains("产品") }) else { return nil }
        var map: [String: Int] = [:]
        for (i, cell) in cells.enumerated() {
            if cell.contains("应用") || cell.contains("产品") {
                map["name"] = i
            } else if cell.contains("一句话") || cell.contains("简介") {
                map["oneLiner"] = i
            } else if cell.contains("Star") {
                map["star"] = i
            } else if cell.contains("更新") {
                map["updated"] = i
            } else if cell.contains("票数") {
                map["votes"] = i
            } else if cell.contains("定价") {
                map["pricing"] = i
            } else if cell.contains("标签") {
                map["tags"] = i
            }
        }
        return map["name"] != nil ? map : nil
    }

    // MARK: 行内元素

    private static let linkRegex = try! NSRegularExpression(pattern: #"\[([^\]]+)\]\((https?://[^)\s]+)\)"#)

    static func firstLink(in text: String) -> (label: String, url: String)? {
        guard let m = linkRegex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let label = text[m.range(at: 1)], let url = text[m.range(at: 2)] else { return nil }
        return (label, url)
    }

    static func allLinks(in text: String) -> [(label: String, url: String)] {
        linkRegex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            guard let label = text[m.range(at: 1)], let url = text[m.range(at: 2)] else { return nil }
            return (label, url)
        }
    }

    private static let bareURLRegex = try! NSRegularExpression(pattern: #"https?://[^\s;,()、'"】\]]+"#)

    static func allURLs(in text: String) -> [String] {
        var urls = bareURLRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { text[$0.range] }
        urls.append(contentsOf: allLinks(in: text).map(\.url))
        var seen: Set<String> = []
        return urls.filter { seen.insert($0).inserted }
    }

    /// bullet 字段:`- **简介**:正文…`(粗体 key + 半/全角冒号)
    private static func bulletField(_ line: String) -> (field: String, value: String)? {
        guard line.hasPrefix("-") else { return nil }
        var s = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("**"),
              let close = s.range(of: "**", range: s.index(s.startIndex, offsetBy: 2) ..< s.endIndex)
        else { return nil }
        let field = String(s[s.index(s.startIndex, offsetBy: 2) ..< close.lowerBound])
        s = String(s[close.upperBound...])
        let value = s.drop(while: { $0 == ":" || $0 == "\u{FF1A}" || $0.isWhitespace })
        return (field, String(value))
    }

    /// 标签行:macOS 为裸行 `标签: a、b`,PH 为 `- 标签: a、b`
    private static func tagsFromLine(_ line: String) -> [String]? {
        var s = line
        if s.hasPrefix("-") {
            s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        guard s.hasPrefix("标签") else { return nil }
        s = String(s.dropFirst("标签".count))
        let value = s.drop { $0 == ":" || $0 == "\u{FF1A}" || $0.isWhitespace }
        let tags = value.components(separatedBy: CharacterSet(charactersIn: "、,,;"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return tags.isEmpty ? nil : tags
    }

    // MARK: 数值

    private static let starRegex = try! NSRegularExpression(pattern: #"(\d+(?:[.,]\d+)?)\s*([kKmM])?"#)

    static func parseStar(_ text: String) -> (display: String, value: Double)? {
        guard let m = starRegex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let rawNumber = text[m.range(at: 1)],
              let number = Double(rawNumber.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let suffix = text[m.range(at: 2)]?.lowercased()
        let multiplier: Double = suffix == "k" ? 1000 : suffix == "m" ? 1_000_000 : 1
        let display = rawNumber + (text[m.range(at: 2)] ?? "")
        return (display, number * multiplier)
    }

    static func parseLeadingInt(_ text: String) -> Int? {
        guard let m = text.range(of: #"\d+"#, options: .regularExpression) else { return nil }
        return Int(text[m])
    }

    static func parseLeadingDate(_ text: String) -> String? {
        guard let m = text.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) else { return nil }
        return String(text[m])
    }
}

// MARK: - 条目构建

/// 同一 URL 在表格与详情段出现时合并为一个条目,保持首现顺序。
private final class BuilderIndex {
    private let source: Source
    private let fileName: String
    private var builders: [String: EntryBuilder] = [:]
    private var order: [String] = []

    init(source: Source, fileName: String) {
        self.source = source
        self.fileName = fileName
    }

    func builder(url: String, name: String) -> EntryBuilder {
        let key = URLNormalizer.key(url)
        if let existing = builders[key] {
            return existing
        }
        let builder = EntryBuilder(name: name, url: url, source: source, fileName: fileName)
        builders[key] = builder
        order.append(key)
        return builder
    }

    func finish() -> [ProjectEntry] {
        order.compactMap { builders[$0]?.makeEntry() }
    }
}

private final class EntryBuilder {
    let url: String
    let source: Source
    let fileName: String
    var name: String

    var tagline: String?
    var oneLiner: String?
    var githubURL: String?
    var websiteURL: String?
    var starDisplay: String?
    var starValue: Double?
    var lastUpdated: String?
    var votes: Int?
    var pricing: String?
    var summary: String?
    var highlights: String?
    var recentActivity: String?
    var collectorNote: String?
    var whyFollow: String?
    var tags: [String] = []

    init(name: String, url: String, source: Source, fileName: String) {
        self.name = name
        self.url = url
        self.source = source
        self.fileName = fileName
    }

    func applyTableRow(_ cells: [String], columns: [String: Int]) {
        func cell(_ key: String) -> String? {
            columns[key].flatMap { $0 < cells.count ? cells[$0] : nil }
        }
        if let v = cell("oneLiner"), !v.isEmpty {
            oneLiner = v
        }
        if let v = cell("star"), !v.isEmpty, let star = DailyReportParser.parseStar(v) {
            starDisplay = star.display
            starValue = star.value
        }
        if let v = cell("updated"), let d = DailyReportParser.parseLeadingDate(v) {
            lastUpdated = d
        }
        if let v = cell("votes"), let n = DailyReportParser.parseLeadingInt(v) {
            votes = n
        }
        if let v = cell("pricing"), v != "—", !v.isEmpty {
            pricing = v
        }
        if let v = cell("tags"), let list = Self.tags(fromDelimited: v) {
            tags = list
        }
    }

    private static func tags(fromDelimited text: String) -> [String]? {
        let list = text.components(separatedBy: CharacterSet(charactersIn: "、,,;"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return list.isEmpty ? nil : list
    }

    func apply(field: String, value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        switch field {
        case "仓库":
            if let repo = DailyReportParser.allURLs(in: trimmed).first {
                githubURL = repo
            }
        case "Star":
            if let star = DailyReportParser.parseStar(trimmed) {
                starDisplay = star.display
                starValue = star.value
            }
        case "最近更新时间":
            lastUpdated = DailyReportParser.parseLeadingDate(trimmed) ?? trimmed
        case "简介": summary = trimmed
        case "亮点": highlights = trimmed
        case "最近动态": recentActivity = trimmed
        case "注意": collectorNote = trimmed
        case "为什么关注": whyFollow = trimmed
        case "票数": votes = DailyReportParser.parseLeadingInt(trimmed)
        case "定价":
            guard !trimmed.hasPrefix("—") else { return }
            // 速览表里的定价更短(如 "Free(MIT)"),详情段的括号说明不覆盖它
            if pricing == nil {
                pricing = trimmed
            }
        case "链接": applyLinksLine(trimmed)
        default: break
        }
    }

    /// PH 的链接行:`PH 产品页 https://…/products/x;官网 https://…`,GitHub 常藏在
    /// markdown 链接里(如 `[MIT 开源](https://github.com/user)`)。
    private func applyLinksLine(_ value: String) {
        websiteURL = pickWebsite(value)
        for (label, url) in DailyReportParser.allLinks(in: value)
            where url.contains("github.com") && label.contains("开源")
        {
            githubURL = url
        }
        if githubURL == nil {
            githubURL = DailyReportParser.allURLs(in: value).first { $0.contains("github.com") }
        }
    }

    /// 官网:优先「官网」字样后的第一个非 PH 链接;否则任一既非 PH 也非 GitHub 的链接。
    private func pickWebsite(_ value: String) -> String? {
        if let range = value.range(of: "官网") {
            let after = String(value[range.upperBound...])
            if let url = DailyReportParser.allURLs(in: after)
                .first(where: { !$0.contains("producthunt.com") })
            {
                return url
            }
        }
        return DailyReportParser.allURLs(in: value)
            .first { !$0.contains("producthunt.com") && !$0.contains("github.com") }
    }

    func makeEntry() -> ProjectEntry {
        ProjectEntry(
            source: source,
            name: name,
            primaryURL: url,
            githubURL: githubURL,
            websiteURL: websiteURL,
            tagline: tagline,
            oneLiner: oneLiner,
            starDisplay: starDisplay,
            starValue: starValue,
            lastUpdated: lastUpdated,
            votes: votes,
            pricing: pricing,
            summary: summary,
            highlights: highlights,
            recentActivity: recentActivity,
            collectorNote: collectorNote,
            whyFollow: whyFollow,
            tags: tags,
            collectedDate: ProjectEntry.date(fromFileName: fileName),
            fileName: fileName
        )
    }
}
