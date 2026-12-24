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
            let summary = page.summary.isEmpty ? "" : " — \(page.summary)"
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
        let itemsByID = Dictionary(uniqueKeysWithValues: library.items.map { ($0.id, $0) })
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
}

// MARK: - 工具定义

extension WikiMCPToolDefinitions {
    static let wikiListDefinition: [String: Any] = [
        "name": "wiki_list",
        "title": "Wiki 页列表",
        "description": "列出全部 Wiki 页（agent 写的主题综述）：页名、标题、一句话、更新日期、引用条数。用户问「帮我查一下 X」时先看这里有没有现成的页。" + AgentHints.wikiRule,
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
                "summary": ["type": "string", "description": "一句话说这页讲什么（列表里显示）"],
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
