import Foundation

// MARK: - Wiki 页（agent 读了条目之后写出来的综述）

//
// 2026-12-01 用户裁决（requirements §4.4）：条目是原料，Wiki 页是 agent 读了原料之后写的综述——
// 「帮我查一下 agent 记忆库」这种问题的答案写成一页存下来，下次直接读、有新条目顺手补。
// 分类只认目录树，Wiki 页不抄分类（两份分类迟早对不上）；页里引用条目写 `[[8 位 id]]`，
// id 由链接恒定推导，条目挪目录不断链。存放：资料库根 `_wiki/<slug>.md`；`_wiki/log.md` 只追加。

nonisolated struct WikiPage: Equatable, Sendable, Identifiable {
    /// 文件名（不含 .md），也是页的身份
    var slug: String
    var title: String
    /// 说这页讲什么：先用「、」列出主题词与产品名，冒号后可再附一句说明（App 的列表显示全文；wiki_list 只取关键词与产品名）
    var summary: String
    var updated: Date
    /// markdown 正文；条目引用写 `[[a1b2c3d4]]`
    var body: String

    var id: String {
        slug
    }

    /// 正文里引用的条目 id（按出现顺序去重）
    var itemRefs: [String] {
        WikiPageCodec.itemRefs(in: body)
    }

    /// 正文里互链的其他 Wiki 页 slug（`[[wiki:slug]]` / `[[wiki:slug|显示名]]`，按出现顺序去重）
    var pageRefs: [String] {
        WikiPageCodec.pageRefs(in: body)
    }
}

nonisolated enum WikiPageError: Error, Equatable {
    case missingTitle
    case invalidSlug(String)
    case notFound(String)
    case malformed(String)
}

extension WikiPageError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingTitle:
            "Wiki 页需要标题。"
        case let .invalidSlug(slug):
            "页名不合法：\(slug)（只能用小写字母、数字、连字符与中文，不能以 _ 或 . 开头）。"
        case let .notFound(slug):
            "找不到 Wiki 页：\(slug)。"
        case let .malformed(reason):
            "Wiki 页格式不对：\(reason)"
        }
    }
}

// MARK: - 编解码（纯函数）

nonisolated enum WikiPageCodec {
    /// 资料库根下放 Wiki 页的文件夹；下划线开头 = 不是分类目录（同 _inbox）
    static let directoryName = "_wiki"
    static let logFileName = "log.md"
    static let logHeader = "# Wiki 日志\n\n只追加：每次新建 / 更新 / 删除一页记一行。\n\n"
    /// 页名最长字符数
    static let slugMaxLength = 60

    static func encode(_ page: WikiPage) -> String {
        """
        ---
        title: \(quoted(page.title))
        summary: \(quoted(page.summary))
        updated: \(page.updated.formatted(.iso8601))
        ---

        \(page.body.trimmingCharacters(in: .whitespacesAndNewlines))

        """
    }

    static func decode(_ text: String, slug: String) throws -> WikiPage {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else { throw WikiPageError.malformed("缺少开头的 ---") }
        let afterOpen = normalized.dropFirst(4)
        guard let close = afterOpen.range(of: "\n---") else { throw WikiPageError.malformed("缺少结尾的 ---") }
        let header = afterOpen[..<close.lowerBound]
        var rest = afterOpen[close.upperBound...]
        // 跳过收尾 --- 那一行剩下的部分
        if let newline = rest.firstIndex(of: "\n") {
            rest = rest[rest.index(after: newline)...]
        } else {
            rest = rest[rest.endIndex...]
        }
        var fields: [String: String] = [:]
        for line in header.split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let raw = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            fields[key] = unquoted(raw)
        }
        guard let title = fields["title"], !title.isEmpty else { throw WikiPageError.missingTitle }
        let updated = fields["updated"].flatMap { try? Date($0, strategy: .iso8601) } ?? .distantPast
        return WikiPage(
            slug: slug,
            title: title,
            summary: fields["summary"] ?? "",
            updated: updated,
            body: rest.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// 正文里 `[[8 位小写 hex]]`（可带 `|显示名`）的条目引用，按出现顺序去重
    static func itemRefs(in body: String) -> [String] {
        var seen = Set<String>()
        var refs: [String] = []
        for match in body.matches(of: itemRefPattern) {
            let id = String(match.output.1)
            if seen.insert(id).inserted {
                refs.append(id)
            }
        }
        return refs
    }

    /// 正文里 `[[wiki:<slug>]]`（可带 `|显示名`）的 Wiki 页互链，按出现顺序去重
    static func pageRefs(in body: String) -> [String] {
        var seen = Set<String>()
        var refs: [String] = []
        for match in body.matches(of: pageRefPattern) {
            let slug = String(match.output.1).trimmingCharacters(in: .whitespaces)
            guard isValidSlug(slug) else { continue }
            if seen.insert(slug).inserted {
                refs.append(slug)
            }
        }
        return refs
    }

    /// 标题 → 页名：与条目文件名同一套规则（a-z0-9 与中文，其余折成 -）；避开 log 与空
    static func slug(for title: String) -> String {
        let made = WikiSlug.make(title)
        if made == "item", !title.lowercased().contains("item") {
            return "page"
        }
        return made == "log" ? "log-page" : made
    }

    /// agent 自带页名时的校验：只许 a-z 0-9 - 与中文；不以 _ . - 开头；不是 log
    static func isValidSlug(_ slug: String) -> Bool {
        guard !slug.isEmpty, slug.count <= slugMaxLength, slug != "log",
              let first = slug.unicodeScalars.first, first != "-"
        else { return false }
        return slug.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x61 ... 0x7A, 0x30 ... 0x39, 0x2D: true
            case 0x4E00 ... 0x9FFF, 0x3400 ... 0x4DBF: true
            default: false
            }
        }
    }

    /// 日志一行：`- 2026-12-01 18:30 · 新建 · 「Agent 记忆库」(agent-记忆库) · 引用 14 条`
    static func logLine(action: String, page: WikiPage, at date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let stamp = String(
            format: "%04d-%02d-%02d %02d:%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0
        )
        return "- \(stamp) · \(action) · 「\(page.title)」(\(page.slug)) · 引用 \(page.itemRefs.count) 条"
    }

    // MARK: 内部

    /// `[[a1b2c3d4]]` 或带显示名的 `[[a1b2c3d4|mem0]]`
    private static var itemRefPattern: Regex<(Substring, Substring, Substring?)> {
        /\[\[([0-9a-f]{8})(?:\|([^\]\n]+))?\]\]/
    }

    /// `[[wiki:slug]]` 或带显示名的 `[[wiki:slug|显示名]]`
    private static var pageRefPattern: Regex<(Substring, Substring, Substring?)> {
        /\[\[wiki:([^\|\]\n]+)(?:\|([^\]\n]+))?\]\]/
    }

    /// 值写成 JSON 字符串（YAML 认双引号字符串）：标题里有冒号、引号也不会把头部写坏
    private static func quoted(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8)
        else { return "\"\"" }
        return text
    }

    private static func unquoted(_ raw: String) -> String {
        guard raw.hasPrefix("\""),
              let value = try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed) as? String
        else { return raw }
        return value
    }
}

// MARK: - 渲染（纯函数）：条目引用 → 可点的链接

nonisolated enum WikiPageRender {
    /// `[[id|显示名]]` 换成 `[显示名](curator-item://id)`；没写显示名用条目标题（GitHub 的长标题缩成 owner/repo）；
    /// 库里没有的换成删除线（有显示名时带上）加「已不在库」。
    /// `[[wiki:slug|显示名]]` 换成 `[显示名](curator-wiki://page/<encoded-slug>)`；不存在的标「页已不存在」。
    static func markdown(
        _ body: String,
        title: (String) -> String?,
        pageTitle: ((String) -> String?)? = nil
    ) -> String {
        let withItems = body.replacing(/\[\[([0-9a-f]{8})(?:\|([^\]\n]+))?\]\]/) { match in
            let id = String(match.output.1)
            let alias = match.output.2
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .flatMap { $0.isEmpty ? nil : $0 }
            guard let resolved = title(id) else {
                return "~~\(alias ?? id)~~（已不在库）"
            }
            return "[\(escapedLinkText(alias ?? shortTitle(resolved)))](\(MarkdownHTML.itemLinkScheme)://\(id))"
        }
        guard let pageTitle else { return withItems }
        return withItems.replacing(/\[\[wiki:([^\|\]\n]+)(?:\|([^\]\n]+))?\]\]/) { match in
            let slug = String(match.output.1).trimmingCharacters(in: .whitespaces)
            let alias = match.output.2
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .flatMap { $0.isEmpty ? nil : $0 }
            guard WikiPageCodec.isValidSlug(slug), let resolved = pageTitle(slug),
                  let url = MarkdownHTML.wikiPageURL(slug: slug)
            else {
                return "~~\(alias ?? slug)~~（页已不存在）"
            }
            return "[\(escapedLinkText(alias ?? resolved))](\(url.absoluteString))"
        }
    }

    /// GitHub 条目的标题是「GitHub - owner/repo: 一长串简介」，放进正文太长：只留 owner/repo
    static func shortTitle(_ title: String) -> String {
        guard let match = title.firstMatch(of: /^GitHub - ([^\s:]+\/[^\s:]+)/) else { return title }
        return String(match.output.1)
    }

    /// 链接文字里的方括号要转义，不然「[EMNLP 2025] MemoryOS」会把链接写断
    private static func escapedLinkText(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
    }
}
