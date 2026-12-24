import Foundation

// MARK: - MCP 工具调度与实现（markdown 进、markdown 出）

//
// 判重沿用 canonicalKey；写全部经应用内 WikiLibrary（FileStore 原子落盘 + 就地更新内存），
// 与界面同一个实例——agent 归位即刻对 UI 可见，无需任何刷新。

@MainActor
enum WikiMCPTools {
    // MARK: 工具调度

    /// 执行工具并返回 (文本, 是否错误)。错误文本以 `not_found:` / `invalid_id:` / `invalid_params:` / `io_error:` 前缀，便于 agent 自愈。
    static func call(
        name: String,
        arguments: [String: Any],
        library: WikiLibrary,
        capture: WikiCaptureService
    ) async -> (String, Bool) {
        switch name {
        case "search": search(arguments, in: library)
        case "tree": tree(in: library)
        case "list_inbox": listInbox(arguments, in: library)
        case "get": get(arguments, in: library)
        case "create": await create(arguments, library: library, capture: capture)
        case "update": update(arguments, in: library)
        case "move": move(arguments, in: library)
        case "move_many": moveMany(arguments, in: library)
        case "propose_move": proposeMove(arguments, in: library)
        case "about": about(arguments, in: library)
        case "delete": delete(arguments, in: library)
        case "wiki_list": wikiList(in: library)
        case "wiki_read": wikiRead(arguments, in: library)
        case "wiki_write": wikiWrite(arguments, in: library)
        case "wiki_delete": wikiDelete(arguments, in: library)
        case "wiki_audit": wikiAudit(arguments, in: library)
        default:
            ("unknown tool: \(name)", true)
        }
    }

    // MARK: search

    private static func search(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let query = (args["query"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !query.isEmpty
        else {
            return ("invalid_params: query 不能为空", true)
        }
        let limit = min(max(1, (args["limit"] as? Int) ?? 20), 100)
        let terms = WikiQuery.terms(of: query)
        let hits = WikiQuery.filtered(library.items, scope: .all, query: query).prefix(limit)
        guard !hits.isEmpty else {
            return ("未找到匹配「\(query)」的条目。", false)
        }
        var lines = ["共 \(hits.count) 条（query: \(query)，多词 AND · 标题100/标签60/链接40/描述30/正文10，分高在前）："]
        for item in hits {
            let summary = item.description?.nonEmpty
                ?? item.body.split(separator: "\n").first.map(String.init)
                ?? ""
            let annotation = terms.map { term in
                "\(term):\(WikiQuery.bestField(item, term: term)?.label ?? "?")"
            }.joined(separator: " ")
            let score = WikiQuery.score(item, terms: terms) ?? 0
            lines.append("- `\(item.id)` · \(item.path) · **\(item.title)** — \(truncate(summary, 80))（\(annotation) · \(score)分）")
        }
        return (lines.joined(separator: "\n"), false)
    }

    // MARK: tree

    private static func tree(in library: WikiLibrary) -> (String, Bool) {
        var lines = ["资料库目录树（每目录条目数，含子目录）："]
        lines.append("- _inbox/（待整理） — \(library.inboxCount) 条")
        let nodes = library.tree
        if nodes.isEmpty {
            lines.append("（暂无已归位的分层目录）")
        } else {
            render(nodes, depth: 0, into: &lines)
        }
        return (lines.joined(separator: "\n"), false)
    }

    private static func render(_ nodes: [WikiTree.Node], depth: Int, into lines: inout [String]) {
        let indent = String(repeating: "  ", count: depth + 1)
        for node in nodes {
            lines.append("\(indent)- \(node.name)/ — \(node.count) 条")
            render(node.children, depth: depth + 1, into: &lines)
        }
    }

    // MARK: list_inbox

    private static func listInbox(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        let pending = library.items.filter { $0.path.hasPrefix("_inbox/") }
        guard !pending.isEmpty else {
            return ("待整理为空 ✓（_inbox 无条目）", false)
        }
        // offset 钳到总数：越界（含超大值）就是一页空的，后面 offset + 页长也不会溢出
        let offset = min(inboxOffset(args), pending.count)
        let page = pending.dropFirst(offset).prefix(inboxPageSize)
        var lines = ["待整理 \(pending.count) 条："]
        for item in page {
            let url = item.url ?? "(无链接)"
            lines.append("- `\(item.id)` · **\(item.title)** · \(url)")
        }
        if let hint = inboxPageHint(offset: offset, shown: page.count, total: pending.count) {
            lines.append(hint)
        }
        return (lines.joined(separator: "\n"), false)
    }

    // MARK: get

    private static func get(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let rawId = args["id"] as? String else {
            return ("invalid_params: 缺少 id", true)
        }
        let id = normalizeId(rawId)
        guard let id else {
            return ("invalid_id: id 应为 8 位小写 hex，如 a1b2c3d4（收到「\(rawId)」）", true)
        }
        do {
            guard let content = try library.rawText(id: id) else {
                return ("not_found: 未找到 id 为 \(id) 的条目", true)
            }
            return (content, false)
        } catch {
            return ("io_error: 读取失败 — \(error)", true)
        }
    }

    // MARK: create

    private static func create(
        _ args: [String: Any],
        library: WikiLibrary,
        capture: WikiCaptureService
    ) async -> (String, Bool) {
        let url = (args["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        guard url != nil || title != nil else {
            return ("invalid_params: 至少提供 url 或 title", true)
        }
        // 裸域名自动补 https（github.com/a/b → https://github.com/a/b）
        var resolvedURL: String?
        if let url {
            guard let fixed = URLFixup.httpsURL(from: url) else {
                return ("invalid_params: 无法识别 url「\(url)」——需要 http(s) 链接或裸域名（如 github.com/a/b）", true)
            }
            resolvedURL = fixed.absoluteString
        }
        var cover: String?
        if let rawCover = (args["cover"] as? String)?.nonEmpty {
            guard let valid = coverURL(rawCover) else {
                return (invalidCoverMessage(rawCover), true)
            }
            cover = valid
        }
        let tags = (args["tags"] as? [String]) ?? []
        let description = (args["description"] as? String)?.nonEmpty
        let body = args["body"] as? String

        var payload = resolvedURL.map { CapturePayload(source: .url, value: $0) }
            ?? CapturePayload(source: .name, value: title ?? "")
        payload.title = title
        payload.tags = tags
        payload.purpose = description
        payload.body = body
        payload.cover = cover

        do {
            let outcome = try await capture.submit(payload)
            switch outcome {
            case let .created(item, degraded):
                let note = degraded ? "\n（提示：未获取到网页元数据；标题/描述可用 update 补全）" : ""
                return ("已收下 → \(item.path)\nid: `\(item.id)`\n\(frontmatterPreview(item))\(note)", false)
            case let .existing(item):
                return ("已在库：《\(item.title)》（id: `\(item.id)`，位置 \(item.path)）——未重复创建", false)
            }
        } catch {
            return ("io_error: 收录失败 — \(error)", true)
        }
    }

    // MARK: update

    private static func update(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let rawId = args["id"] as? String else {
            return ("invalid_params: 缺少 id", true)
        }
        guard let id = normalizeId(rawId) else {
            return ("invalid_id: id 应为 8 位小写 hex，如 a1b2c3d4（收到「\(rawId)」）", true)
        }
        guard var item = library.item(id: id) else {
            return ("not_found: 未找到 id 为 \(id) 的条目", true)
        }
        let textChanged = applyTextFields(args, to: &item)
        let choice = applyChoiceFields(args, to: &item)
        if let rejection = choice.rejection {
            return (rejection, true)
        }
        let changed = textChanged + choice.changed
        guard !changed.isEmpty else {
            return ("invalid_params: 未提供任何可更新字段（title/description/tags/starred/note/url/status/cover/body）", true)
        }
        do {
            _ = try library.update(item)
            return ("已更新 `\(id)`（\(changed.joined(separator: ", "))）\n\(frontmatterPreview(library.item(id: id) ?? item))", false)
        } catch {
            return ("io_error: 保存失败 — \(error)", true)
        }
    }

    /// 不会失败的字段：给什么写什么（空串 = 清除）。返回改了哪些字段。
    /// body 是正文整体替换（原样保存）：agent 整理 GitHub / PH 条目时，把四行摘要写在正文顶部后整篇写回。
    private static func applyTextFields(_ args: [String: Any], to item: inout WikiItem) -> [String] {
        var changed: [String] = []
        if let title = (args["title"] as? String)?.nonEmpty {
            item.title = title
            changed.append("title")
        }
        if args.keys.contains("description") {
            item.description = (args["description"] as? String)?.nonEmpty
            changed.append("description")
        }
        if let tags = args["tags"] as? [String] {
            item.tags = tags
            changed.append("tags")
        }
        if let starred = args["starred"] as? Bool {
            item.starred = starred
            changed.append("starred")
        }
        if args.keys.contains("note") {
            item.note = (args["note"] as? String) ?? ""
            changed.append("note")
        }
        if let url = (args["url"] as? String)?.nonEmpty {
            item.url = url
            changed.append("url")
        }
        if args.keys.contains("body") {
            item.body = (args["body"] as? String) ?? ""
            changed.append("body")
        }
        return changed
    }

    /// 取值有约束、可能被拒的字段（status / cover）。被拒时带着错误文本返回，调用方不落盘。
    private static func applyChoiceFields(_ args: [String: Any], to item: inout WikiItem) -> (changed: [String], rejection: String?) {
        var changed: [String] = []
        if args.keys.contains("status") {
            let raw = (args["status"] as? String)?.nonEmpty
            if let raw {
                guard let parsed = ItemStatus(rawValue: raw) else {
                    return (changed, "invalid_status: status 只能是 wants / tried / using / abandoned（传空串清除，收到「\(raw)」）")
                }
                item.status = parsed
            } else {
                item.status = nil
            }
            changed.append("status")
        }
        if args.keys.contains("cover") {
            switch coverPatch(args["cover"]) {
            case let .set(cover): item.cover = cover
            case .clear: item.cover = nil
            case let .invalid(raw): return (changed, invalidCoverMessage(raw))
            }
            changed.append("cover")
        }
        return (changed, nil)
    }

    // MARK: propose_move（建议归位，不动文件）

    private static func proposeMove(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let rawId = args["id"] as? String else {
            return ("invalid_params: 缺少 id", true)
        }
        guard let id = normalizeId(rawId) else {
            return ("invalid_id: id 应为 8 位小写 hex，如 a1b2c3d4（收到「\(rawId)」）", true)
        }
        guard library.item(id: id) != nil else {
            return ("not_found: 未找到 id 为 \(id) 的条目", true)
        }
        guard let dest = (args["dest_dir"] as? String)?.nonEmpty,
              let reason = (args["reason"] as? String)?.nonEmpty
        else {
            return ("invalid_params: propose_move 需要 dest_dir（建议目录）和 reason（一句话理由）", true)
        }
        let safeDest = sanitizeProposedDir(dest)
        do {
            try library.proposeMove(id: id, destDir: safeDest, reason: reason)
            let count = library.pendingProposals.count
            return ("已提交建议 `\(id)` → `\(safeDest)`（待确认 \(count) 条，等人拍板——app 里逐条采纳/否决）", false)
        } catch {
            return ("io_error: 无法提交建议 — \(error)", true)
        }
    }

    /// 与 FileStore.sanitizedDir 同语义的最小化版：去根斜杠、.、．．、空段
    private static func sanitizeProposedDir(_ raw: String) -> String {
        var parts: [String] = []
        for component in raw.split(separator: "/").map(String.init) {
            switch component {
            case "", ".", "..": continue
            default: parts.append(component)
            }
        }
        return parts.joined(separator: "/")
    }

    // MARK: about（整理手册，任何 MCP 对端可读）

    private static func about(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        ("```markdown\n" + AgentManual.aboutMarkdown + "\n```\n_当前资料库根：`\(library.root.path)`_", false)
    }

    // MARK: move

    private static func move(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let rawId = args["id"] as? String else {
            return ("invalid_params: 缺少 id", true)
        }
        guard let id = normalizeId(rawId) else {
            return ("invalid_id: id 应为 8 位小写 hex，如 a1b2c3d4（收到「\(rawId)」）", true)
        }
        guard let dest = (args["dest_dir"] as? String)?.nonEmpty else {
            return ("invalid_params: 缺少 dest_dir", true)
        }
        guard library.item(id: id) != nil else {
            return ("not_found: 未找到 id 为 \(id) 的条目", true)
        }
        do {
            let moved = try library.move(id: id, toDirectory: dest)
            return ("已归位 → \(moved.path)", false)
        } catch let error as FileStoreError {
            switch error {
            case let .unsafePath(path):
                return ("invalid_params: dest_dir 不合法「\(path)」——不允许绝对路径与 `..`", true)
            case .notFound:
                return ("not_found: 条目文件不存在（外部移动过？）", true)
            case .missingPath:
                return ("io_error: 条目缺少路径", true)
            case .duplicate:
                return ("io_error: 移动失败 — \(error.localizedDescription)", true)
            }
        } catch {
            return ("io_error: 移动失败 — \(error)", true)
        }
    }

    // MARK: delete

    private static func delete(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        guard let rawId = args["id"] as? String else {
            return ("invalid_params: 缺少 id", true)
        }
        guard let id = normalizeId(rawId) else {
            return ("invalid_id: id 应为 8 位小写 hex，如 a1b2c3d4（收到「\(rawId)」）", true)
        }
        guard let item = library.item(id: id) else {
            return ("not_found: 未找到 id 为 \(id) 的条目", true)
        }
        do {
            try library.delete(id: id)
            return ("已移入废纸篓：《\(item.title)》（id: `\(id)`）——可在废纸篓恢复", false)
        } catch {
            return ("io_error: 删除失败 — \(error)", true)
        }
    }

    // MARK: 内部工具

    nonisolated static func normalizeId(_ raw: String) -> String? {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lowered.count == 8, lowered.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else {
            return nil
        }
        return lowered
    }

    nonisolated static func truncate(_ text: String, _ limit: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return collapsed.count > limit ? String(collapsed.prefix(limit)) + "…" : collapsed
    }

    private static func frontmatterPreview(_ item: WikiItem) -> String {
        var lines = ["---"]
        lines.append("id: \(item.id)")
        lines.append("title: \(item.title)")
        if let url = item.url {
            lines.append("url: \(url)")
        }
        if !item.tags.isEmpty {
            lines.append("tags: [\(item.tags.joined(separator: ", "))]")
        }
        if let cover = item.cover {
            lines.append("cover: \(cover)")
        }
        lines.append("path: \(item.path)")
        lines.append("---")
        return lines.joined(separator: "\n")
    }
}

// MARK: - 封面（cover）校验

extension WikiMCPTools {
    /// 封面只收 http(s) 绝对地址（带主机）；其余（file:、javascript:、相对路径）一律拒收
    nonisolated static func coverURL(_ raw: String) -> String? {
        guard
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            url.host?.isEmpty == false
        else { return nil }
        return url.absoluteString
    }

    enum CoverPatch: Equatable {
        case set(String)
        case clear
        case invalid(String)
    }

    /// update 的 cover：空串 = 清除；合法 http(s) 地址 = 设置；其余（含非字符串）= 拒收、不改原值
    static func coverPatch(_ raw: Any?) -> CoverPatch {
        guard let text = raw as? String else { return .invalid(String(describing: raw ?? "")) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .clear
        }
        return coverURL(trimmed).map(CoverPatch.set) ?? .invalid(trimmed)
    }

    static func invalidCoverMessage(_ raw: String) -> String {
        "invalid_params: cover 需要 http(s) 图片地址（收到「\(raw)」）"
    }
}

// MARK: - move_many（批量归位：逐条生效，失败逐条列出）

extension WikiMCPTools {
    /// moves 形状不对（不是对象数组）→ invalid_params、isError，一条都不动。
    /// 形状对就逐条交给单个 `move`（同一段校验与执行代码）：成功的照常移动，失败的照常记下，不整体回滚。
    private static func moveMany(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        switch parseMoveEntries(args["moves"]) {
        case let .entries(entries):
            moveEach(entries, in: library)
        case let .malformed(reason):
            ("invalid_params: \(reason)", true)
        }
    }

    private static func moveEach(_ entries: [[String: Any]], in library: WikiLibrary) -> (String, Bool) {
        var moved = 0
        var failures: [String] = []
        for entry in entries {
            // 失败时 move 的错误文本（带 not_found: / invalid_params: 等前缀）就是这一条的原因
            let (text, isError) = move(entry, in: library)
            if isError {
                failures.append("\(moveEntryLabel(entry)) — \(text)")
            } else {
                moved += 1
            }
        }
        // isError 只在「一条都没成功且入参非空」时为 true
        return (moveManyReport(moved: moved, failures: failures), moved == 0 && !entries.isEmpty)
    }

    /// 失败行开头的 id：入参里的字符串（去空白）原样；没给或不是字符串 = ？
    nonisolated static func moveEntryLabel(_ entry: [String: Any]) -> String {
        guard let raw = entry["id"] as? String else { return "?" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "?" : trimmed
    }

    /// parseMoveEntries 的结果：对象数组，或一句「形状不对」的原因
    nonisolated enum ParsedMoves {
        case entries([[String: Any]])
        case malformed(String)
    }

    /// moves 必须是对象数组 [{id, dest_dir}]；不是 → 一句原因
    nonisolated static func parseMoveEntries(_ raw: Any?) -> ParsedMoves {
        guard let list = raw as? [Any] else {
            return .malformed(raw == nil ? "缺少 moves（应为 [{id, dest_dir}] 数组）" : "moves 应为对象数组 [{id, dest_dir}]")
        }
        guard let entries = list as? [[String: Any]] else {
            return .malformed("moves 的每一项都应是 {id, dest_dir} 对象")
        }
        return .entries(entries)
    }

    nonisolated static let moveManyFailureListLimit = 20

    /// 首行「已归位 n 条，失败 m 条。」，其后逐条列失败项（id — 原因），最多列 20 条
    nonisolated static func moveManyReport(moved: Int, failures: [String]) -> String {
        var lines = ["已归位 \(moved) 条，失败 \(failures.count) 条。"]
        lines.append(contentsOf: failures.prefix(moveManyFailureListLimit))
        if failures.count > moveManyFailureListLimit {
            lines.append("… 其余 \(failures.count - moveManyFailureListLimit) 条失败未列出")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - list_inbox 翻页（纯函数）

extension WikiMCPTools {
    /// list_inbox 每页最多列这么多条
    nonisolated static let inboxPageSize = 200

    /// list_inbox 的 offset：整数；缺省或类型不对 = 0，负数当 0
    nonisolated static func inboxOffset(_ args: [String: Any]) -> Int {
        max(0, (args["offset"] as? Int) ?? 0)
    }

    /// 清单没显示全（前面跳过了、或后面还有）时的一行翻页提示；显示全了 = nil
    nonisolated static func inboxPageHint(offset: Int, shown: Int, total: Int) -> String? {
        guard offset > 0 || offset + shown < total else { return nil }
        guard shown > 0 else {
            return "（本页无条目，共 \(total) 条；offset 超出范围，用 offset 翻页）"
        }
        return "（本页第 \(offset + 1)–\(offset + shown) 条，共 \(total) 条；用 offset 翻页）"
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
