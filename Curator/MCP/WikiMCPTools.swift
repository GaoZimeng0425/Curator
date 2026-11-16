import Foundation

// MARK: - 8 个 MCP 工具的定义与实现（markdown 进、markdown 出）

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
    ) async -> (text: String, isError: Bool) {
        switch name {
        case "search": search(arguments, in: library)
        case "tree": tree(in: library)
        case "list_inbox": listInbox(in: library)
        case "get": get(arguments, in: library)
        case "create": await create(arguments, library: library, capture: capture)
        case "update": update(arguments, in: library)
        case "move": move(arguments, in: library)
        case "propose_move": proposeMove(arguments, in: library)
        case "about": about(arguments, in: library)
        case "delete": delete(arguments, in: library)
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

    private static func listInbox(in library: WikiLibrary) -> (String, Bool) {
        let pending = library.items.filter { $0.path.hasPrefix("_inbox/") }
        guard !pending.isEmpty else {
            return ("待整理为空 ✓（_inbox 无条目）", false)
        }
        var lines = ["待整理 \(pending.count) 条："]
        for item in pending.prefix(200) {
            let url = item.url ?? "(无链接)"
            lines.append("- `\(item.id)` · **\(item.title)** · \(url)")
        }
        if pending.count > 200 {
            lines.append("… 其余 \(pending.count - 200) 条省略")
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
        var changed: [String] = []
        if let title = (args["title"] as? String)?.nonEmpty {
            item.title = title
            changed.append("title")
        }
        if args.keys.contains("description") {
            let value = (args["description"] as? String)?.nonEmpty
            item.description = value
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
        if args.keys.contains("status") {
            let raw = (args["status"] as? String)?.nonEmpty
            if let raw {
                guard let parsed = ItemStatus(rawValue: raw) else {
                    return ("invalid_status: status 只能是 wants / tried / using / abandoned（传空串清除，收到「\(raw)」）", true)
                }
                item.status = parsed
            } else {
                item.status = nil
            }
            changed.append("status")
        }
        if args.keys.contains("note") {
            item.note = (args["note"] as? String) ?? ""
            changed.append("note")
        }
        if let url = (args["url"] as? String)?.nonEmpty {
            item.url = url
            changed.append("url")
        }
        if args.keys.contains("cover") {
            switch coverPatch(args["cover"]) {
            case let .set(cover): item.cover = cover
            case .clear: item.cover = nil
            case let .invalid(raw): return (invalidCoverMessage(raw), true)
            }
            changed.append("cover")
        }
        guard !changed.isEmpty else {
            return ("invalid_params: 未提供任何可更新字段（title/description/tags/starred/note/url/status/cover）", true)
        }
        do {
            _ = try library.update(item)
            return ("已更新 `\(id)`（\(changed.joined(separator: ", "))）\n\(frontmatterPreview(library.item(id: id) ?? item))", false)
        } catch {
            return ("io_error: 保存失败 — \(error)", true)
        }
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

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
