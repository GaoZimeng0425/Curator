import Foundation

// MARK: - MCP 的 Wiki 页工具（wiki_list / wiki_read / wiki_write / wiki_delete）

//
// 2026-12-01 用户裁决：Wiki 页由 agent 直接写（不走建议-确认），每次写在 _wiki/log.md 记一行；
// 页不移动、不删除任何条目，写得不好删掉就行。流程写在 AgentManual「Wiki 层」与 AgentHints.wikiRule。

extension WikiMCPTools {
    // MARK: wiki_list

    static func wikiList(in library: WikiLibrary) -> (String, Bool) {
        let pages = library.pages
        guard !pages.isEmpty else {
            return ("还没有 Wiki 页。用户问到某个主题（如「帮我查一下 agent 记忆库」）时，search / get 读条目后用 wiki_write 写成一页。", false)
        }
        var lines = ["共 \(pages.count) 页（更新时间倒序）："]
        for page in pages {
            let summary = page.summary.isEmpty ? "" : " — \(indexSummary(page.summary))"
            lines.append("- `\(page.slug)` · **\(page.title)**\(summary)（更新于 \(dayText(page.updated)) · 引用 \(page.itemRefs.count) 条）")
        }
        return (lines.joined(separator: "\n"), false)
    }

    // MARK: wiki_read

    static func wikiRead(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let slug = trimmedString(args["slug"]) else {
            return ("invalid_params: 缺少 slug（见 wiki_list）", true)
        }
        guard let page = library.page(slug: slug) else {
            return ("not_found: 没有页名为 \(slug) 的 Wiki 页（见 wiki_list）", true)
        }
        var lines = [WikiPageCodec.encode(page), "---", "引用的条目（\(page.itemRefs.count)）："]
        for id in page.itemRefs {
            if let item = library.item(id: id) {
                lines.append("- `\(id)` · \(item.title)（\(item.path)）")
            } else {
                lines.append("- `\(id)` · （已不在库：删掉这处引用，或换成现在的条目）")
            }
        }
        return (lines.joined(separator: "\n"), false)
    }

    // MARK: wiki_write

    static func wikiWrite(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let title = trimmedString(args["title"]), let body = trimmedString(args["body"]) else {
            return ("invalid_params: wiki_write 需要 title（页标题）与 body（markdown 正文，条目写 [[8 位 id]]）", true)
        }
        let summary = trimmedString(args["summary"]) ?? ""
        do {
            let result = try library.writePage(slug: trimmedString(args["slug"]), title: title, summary: summary, body: body)
            let page = result.page
            var lines = [
                "\(result.created ? "已新建" : "已更新") Wiki 页 `\(page.slug)`「\(page.title)」：引用 \(page.itemRefs.count) 条。日志已记入 _wiki/log.md。",
            ]
            let missing = page.itemRefs.filter { library.item(id: $0) == nil }
            if !missing.isEmpty {
                lines.append("注意：这些编号不在库里，页上会显示为「已不在库」：" + missing.map { "`\($0)`" }.joined(separator: "、"))
            }
            let missingPages = page.pageRefs.filter { library.page(slug: $0) == nil }
            if !missingPages.isEmpty {
                lines.append("注意：这些 Wiki 页互链还不存在：" + missingPages.map { "`\($0)`" }.joined(separator: "、"))
            }
            return (lines.joined(separator: "\n"), false)
        } catch let error as WikiPageError {
            return ("invalid_params: \(error.localizedDescription)", true)
        } catch {
            return ("io_error: 写入失败 — \(error.localizedDescription)", true)
        }
    }

    // MARK: wiki_delete

    static func wikiDelete(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let slug = trimmedString(args["slug"]) else {
            return ("invalid_params: 缺少 slug（见 wiki_list）", true)
        }
        do {
            try library.deletePage(slug: slug)
            return ("已删除 Wiki 页 `\(slug)`（移入废纸篓，可恢复；日志已记）", false)
        } catch WikiPageError.notFound {
            return ("not_found: 没有页名为 \(slug) 的 Wiki 页", true)
        } catch {
            return ("io_error: 删除失败 — \(error.localizedDescription)", true)
        }
    }

    // MARK: wiki_audit

    /// 巡检已有 Wiki 页（断链 / 新进未收录条目）+ 找出缺综述的跨目录主题聚集点（与 App 图谱 Tab 3 同一套算法）
    static func wikiAudit(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        let limit = min(max(1, (args["limit"] as? Int) ?? 18), 40)
        let report = WikiGraphAudit.build(items: library.items, pages: library.pages, maxGaps: limit)
        let itemsByID = WikiGraph.itemsByID(library.items)
        return (report.markdownReport(itemsByID: itemsByID), false)
    }

    // MARK: 内部

    private static func trimmedString(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private static func dayText(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: 索引里的摘要（2026-12-28 用户定：索引瘦身做在 wiki_list 这一层，页头摘要本身不动）

    /// `wiki_list` 里一页显示的摘要。页头摘要常写成「关键词、关键词…：一句说明——库里 N 条按用途归类、对比、怎么选」：
    /// 路由靠的是关键词和产品名，说明里的小节名要读页时才用得上，留在索引里只占 token。
    /// 关键词表（冒号前用「、」隔开的项不少于 4 个）原样保留，冒号后只挑出产品名接在后面；
    /// 关键词表更短的页，说明本身就是关键词，只去掉结尾的套话。
    static func indexSummary(_ summary: String) -> String {
        let text = withoutBoilerplate(summary)
        guard let colon = text.firstIndex(of: "：") else { return text }
        let head = withoutCountClause(String(text[..<colon]))
        let tail = String(text[text.index(after: colon)...])
        guard head.filter({ $0 == "、" }).count >= 3 else { return text }
        var names: [String] = []
        for name in productNames(in: tail, listed: head) where !names.contains(name) {
            names.append(name)
        }
        return names.isEmpty ? head : head + "：" + names.joined(separator: "、")
    }

    /// 结尾的「——库里三十多条按用途归类、对比、怎么选」「，按路线归类、对比、怎么选」一类套话
    private static func withoutBoilerplate(_ text: String) -> String {
        text.replacing(countClauseAndSortPattern, with: "", maxReplacements: 1)
            .replacing(sortTailPattern, with: "", maxReplacements: 1)
    }

    /// 关键词表末尾的「——库里六十多条」
    private static func withoutCountClause(_ head: String) -> String {
        head.replacing(countClausePattern, with: "", maxReplacements: 1)
    }

    /// 说明里的产品名：拉丁字母连写的名字，中间带空格的算一个（「Book's Story」「Steam Frame」）。
    /// 「apple/container」的斜杠是名字的一部分，整个留着；「Signal/Telegram/Matrix」这种斜杠连写的几个，
    /// 关键词表里已经列过的去掉，只留没列过的。Mac、AI 这类只说明平台或性质、不指向某个产品的词不算名字。
    private static func productNames(in tail: String, listed head: String) -> [String] {
        tail.matches(of: latinNamePattern).compactMap { match in
            // 「CleanShot X 替代」里的 X 是型号字母，不是名字的一部分
            var words = match.output.split(separator: " ")
            while words.first?.count == 1 { words.removeFirst() }
            while words.last?.count == 1 { words.removeLast() }
            let name = words.joined(separator: " ")
            guard isProductName(name) else { return nil }
            let parts = name.split(separator: "/")
            let unlisted = parts.filter { head.range(of: $0, options: .caseInsensitive) == nil }
            if unlisted.count == parts.count { return name }
            return unlisted.isEmpty ? nil : unlisted.joined(separator: "/")
        }
    }

    private static func isProductName(_ text: String) -> Bool {
        text.split(whereSeparator: { " /+".contains($0) }).contains { word in
            word.count >= 2 && word.contains(where: \.isLetter) && !genericWords.contains(word.lowercased())
        }
    }

    /// 只说明平台或性质、不指向某个产品的拉丁词
    private static let genericWords: Set<String> = [
        "ai", "mac", "macos", "macbook", "iphone", "ipad", "ios", "android", "windows", "linux", "pc", "gui",
        "app", "cli", "mcp", "api", "agent", "bot", "ide", "pdf", "ssh", "tui", "os", "usb", "im",
    ]

    private static var countClauseAndSortPattern: Regex<Substring> {
        /(?:——|，)?\s*库里[^，；]*?[，]?\s*按[^，；]*?(?:归类|分类)(?:、对比)?(?:、怎么选)?。?$/
    }

    private static var sortTailPattern: Regex<Substring> {
        /，\s*按[^，；]*?(?:归类|分类|导读)(?:、对比)?(?:、怎么选)?。?$/
    }

    private static var countClausePattern: Regex<Substring> {
        /——\s*库里[^，；]*$/
    }

    private static var latinNamePattern: Regex<Substring> {
        /[A-Za-z0-9][A-Za-z0-9.'_+\/-]*(?: [A-Za-z0-9][A-Za-z0-9.'_+\/-]*)*/
    }
}

// MARK: - 工具定义

extension WikiMCPToolDefinitions {
    static let wikiListDefinition: [String: Any] = [
        "name": "wiki_list",
        "title": "Wiki 页列表",
        "description": "列出全部 Wiki 页（agent 写的主题综述）：页名、标题、关键词与产品名、更新日期、引用条数。每页只列摘要里的关键词和产品名，完整的摘要与正文用 wiki_read。用户问「帮我查一下 X」时先看这里有没有现成的页。" + AgentHints.wikiRule,
        "inputSchema": objectSchema(properties: [:], required: []),
    ]

    static let wikiReadDefinition: [String: Any] = [
        "name": "wiki_read",
        "title": "读 Wiki 页",
        "description": "读一页的完整 markdown，并列出它引用的条目（编号 · 标题 · 所在目录；已不在库的会标出来）。",
        "inputSchema": objectSchema(
            properties: [
                "slug": ["type": "string", "description": "页名（见 wiki_list）"],
            ],
            required: ["slug"]
        ),
    ]

    static let wikiWriteDefinition: [String: Any] = [
        "name": "wiki_write",
        "title": "写 Wiki 页（新建或更新）",
        "description": "把一个主题的答案写成一页存进资料库（_wiki/<slug>.md），下次直接读。同名即覆盖（更新时先 wiki_read，再写完整的新版本）。正文是 markdown：综述、对比、怎么选，引用条目写 [[8 位 id|短名]]（如 [[e273e10f|mem0]]，app 里显示成可点的「mem0」）；表格一格只放短内容，一组项目多时用列表。不移动、不修改任何条目；每次写自动记日志。" + AgentHints.wikiRule,
        "inputSchema": objectSchema(
            properties: [
                "title": ["type": "string", "description": "页标题，如「Agent 记忆库」"],
                "summary": ["type": "string", "description": "这页讲什么，给 wiki_list 当路由用：先用「、」列出主题词与产品名，冒号后可再附一句说明（wiki_list 只显示关键词和说明里的产品名，App 的列表显示全文）"],
                "body": ["type": "string", "description": "markdown 正文；条目写 [[a1b2c3d4|短名]]"],
                "slug": ["type": "string", "description": "页名（可选）：缺省按标题生成；更新已有页时传它的页名"],
            ],
            required: ["title", "summary", "body"]
        ),
    ]

    static let wikiDeleteDefinition: [String: Any] = [
        "name": "wiki_delete",
        "title": "删 Wiki 页",
        "description": "删一页（移入废纸篓，可恢复）。只删 Wiki 页，不碰任何条目。",
        "inputSchema": objectSchema(
            properties: [
                "slug": ["type": "string", "description": "页名（见 wiki_list）"],
            ],
            required: ["slug"]
        ),
    ]

    static let wikiAuditDefinition: [String: Any] = [
        "name": "wiki_audit",
        "title": "Wiki 巡检与图谱盲区",
        "description": "巡检已有 Wiki 页的失效条目引用、失效页互链与新进未收录的相关条目，并列出跨目录高密度但尚无综述页的主题聚集点（与 App 图谱「盲区发现」同一份结果）。",
        "inputSchema": objectSchema(
            properties: [
                "limit": ["type": "integer", "description": "最多返回多少个缺综述盲区，默认 18，上限 40", "minimum": 1, "maximum": 40],
            ],
            required: []
        ),
    ]
}
