import Foundation

// MARK: - frontmatter 编解码

//
// 文件 = `---\n` + frontmatter(YAML 子集) + `---\n` + body。
// 支持: 顶层 `key: value` 标量 / `[a, b]` 流式列表 / `- a` 块式列表(宽容) /
// `|` `|-` 字面块 / 双引号与单引号标量。未知键整段原样保留(FrontmatterExtra)。
// 不支持也永不写出: 嵌套映射、多行流式、anchors。

nonisolated enum FrontmatterCodec {
    enum CodecError: Error, Equatable {
        case missingFrontmatter
        case missingField(String)
        case invalidValue(key: String, detail: String)
    }

    // MARK: 编码

    nonisolated static func encode(_ item: WikiItem) -> String {
        var lines = ["---"]
        lines.append("id: \(yamlScalar(item.id))")
        lines.append("title: \(yamlScalar(item.title))")
        if let url = item.url, !url.isEmpty {
            lines.append("url: \(yamlScalar(url))")
        }
        if let site = item.site, !site.isEmpty {
            lines.append("site: \(yamlScalar(site))")
        }
        lines.append("type: \(item.type.rawValue)")
        lines.append("tags: \(yamlFlowList(item.tags))")
        lines.append("starred: \(item.starred ? "true" : "false")")
        if let status = item.status {
            lines.append("status: \(status.rawValue)")
        }
        lines.append("created: \(makeISO8601().string(from: item.created))")
        lines.append("source: \(item.source.rawValue)")
        if let description = item.description, !description.isEmpty {
            lines.append("description: \(yamlScalar(description))")
        }
        if let image = item.image, !image.isEmpty {
            lines.append("image: \(yamlScalar(image))")
        }
        if let cover = item.cover, !cover.isEmpty {
            lines.append("cover: \(yamlScalar(cover))")
        }
        // 视频字段（契约 C1）：键序钉在 cover 之后、combo 之前——仅追加可选键，
        // 旧档缺键解码为 nil，向后兼容。
        if let author = item.author, !author.isEmpty {
            lines.append("author: \(yamlScalar(author))")
        }
        if let duration = item.duration {
            lines.append("duration: \(duration)")
        }
        if !item.combo.isEmpty {
            lines.append("combo: \(yamlFlowList(item.combo))")
        }
        if !item.note.isEmpty {
            lines.append(contentsOf: literalBlock("note", item.note))
        }
        for extra in item.extra {
            // 未知键原样放回（agent 写的键不归我们管，只保证不丢）
            lines.append(contentsOf: extra.lines)
        }
        lines.append("---")
        lines.append(body(normalized: item.body))
        return lines.joined(separator: "\n")
    }

    // MARK: 解码

    nonisolated static func decode(_ text: String, path: String) throws -> WikiItem {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else { throw CodecError.missingFrontmatter }
        let afterOpen = normalized.dropFirst(4)
        guard let closeRange = afterOpen.range(of: "\n---\n") ?? afterOpen.range(of: "\n---") else {
            throw CodecError.missingFrontmatter
        }
        let frontmatterText = String(afterOpen[afterOpen.startIndex ..< closeRange.lowerBound])
        var body = String(afterOpen[closeRange.upperBound...])
        // 闭合标记后恰好一个换行，其余即正文；吞掉前导空行
        while body.hasPrefix("\n") {
            body.removeFirst()
        }

        var statusExtra: FrontmatterExtra?
        let parsedStatus: ItemStatus? = {
            let records = splitTopLevel(frontmatterText)
            guard let field = records.first(where: { $0.key == "status" }),
                  let raw = scalar(field) else { return nil }
            let parsed = ItemStatus(rawValue: raw)
            if parsed == nil {
                statusExtra = FrontmatterExtra(lines: field.rawLines)
            }
            return parsed
        }()
        let records = splitTopLevel(frontmatterText)
        // 已知键入 values（重复键打入 extra 不猜）；未知键全部原样进 extra，保持原文相对顺序
        let knownOrder = [
            "id", "title", "url", "site", "type", "tags", "starred", "status", "created",
            "source", "description", "image", "cover", "author", "duration", "combo", "note",
        ]
        var knownSet = Set(knownOrder)
        knownSet.insert("status")
        var values: [String: ParsedField] = [:]
        var extras: [FrontmatterExtra] = []
        for record in records {
            if knownSet.contains(record.key), values[record.key] == nil {
                values[record.key] = record
            } else {
                extras.append(FrontmatterExtra(lines: record.rawLines))
            }
        }

        guard let idField = values["id"], let id = scalar(idField), !id.isEmpty else {
            throw CodecError.missingField("id")
        }
        guard let titleField = values["title"], let title = scalar(titleField), !title.isEmpty else {
            throw CodecError.missingField("title")
        }
        guard let typeField = values["type"], let typeRaw = scalar(typeField) else {
            throw CodecError.missingField("type")
        }
        guard let type = ItemType(rawValue: typeRaw) else {
            throw CodecError.invalidValue(key: "type", detail: typeRaw)
        }
        guard let createdField = values["created"], let createdRaw = scalar(createdField),
              let created = parseDate(createdRaw)
        else {
            throw CodecError.missingField("created")
        }

        let sourceRaw = values["source"].flatMap(scalar) ?? WikiSource.manual.rawValue
        guard let source = WikiSource(rawValue: sourceRaw) else {
            throw CodecError.invalidValue(key: "source", detail: sourceRaw)
        }

        if let statusExtra {
            extras.append(statusExtra)
        }
        return WikiItem(
            id: id,
            title: title,
            url: values["url"].flatMap(nonEmptyScalar),
            site: values["site"].flatMap(nonEmptyScalar),
            type: type,
            tags: values["tags"].map(list) ?? [],
            starred: values["starred"].flatMap(scalar).map { ["true", "yes", "1"].contains($0.lowercased()) } ?? false,
            created: created,
            source: source,
            description: values["description"].flatMap(nonEmptyScalar),
            image: values["image"].flatMap(nonEmptyScalar),
            cover: values["cover"].flatMap(nonEmptyScalar),
            author: values["author"].flatMap(nonEmptyScalar),
            // duration 容错：非数字按缺键容忍为 nil（NFR-S4 响应/存量档不可信输入）
            duration: values["duration"].flatMap(scalar).flatMap(Int.init),
            combo: values["combo"].map(list) ?? [],
            note: values["note"].map(literalOrScalar) ?? "",
            status: parsedStatus,
            body: body,
            path: path,
            extra: extras
        )
    }

    // MARK: 内部：记录切分

    nonisolated struct ParsedField {
        var key: String
        /// 键名所在行(含 `key:` 与其后的行内值)
        var headLine: String
        /// 键名行之后的附属行（缩进行 / `- ` 行 / 字面块行 / 空行）
        var lines: [String]
        var rawLines: [String] {
            [headLine] + lines
        }
    }

    /// 按顶层键切行：`^[A-Za-z0-9_-]+:` 开启新记录，其余行归入当前记录。
    nonisolated static func splitTopLevel(_ frontmatter: String) -> [ParsedField] {
        var records: [ParsedField] = []
        let keyPattern = /^([A-Za-z0-9_-]+):(.*)$/
        for rawLine in frontmatter.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if let match = line.wholeMatch(of: keyPattern) {
                records.append(ParsedField(
                    key: String(match.1),
                    headLine: line,
                    lines: []
                ))
            } else if !records.isEmpty {
                records[records.count - 1].lines.append(line)
            }
            // 首个顶层键之前的行（注释等）：无人认领，解码时作为 extra 之前的噪音丢弃——
            // 我们自己从不写出前导注释，agent 若写了也不该被我们重排，故整体丢弃是安全的。
        }
        return records
    }

    // MARK: 内部：字段取值

    /// 行内标量（`key: value`）；空头返回 nil。单双引号自动剥离。
    nonisolated static func scalar(_ field: ParsedField) -> String? {
        let head = field.headLine
        guard let colon = head.firstIndex(of: ":") else { return nil }
        var value = String(head[head.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        // 行内注释:`value # comment`——仅当 # 前有空白时剥离
        if let commentRange = value.range(of: " #") {
            value = String(value[value.startIndex ..< commentRange.lowerBound])
                .trimmingCharacters(in: .whitespaces)
        }
        return unquote(value)
    }

    nonisolated static func nonEmptyScalar(_ field: ParsedField) -> String? {
        scalar(field).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// 列表:流式 `[a, b]` 优先;否则块式 `- a` 行。
    nonisolated static func list(_ field: ParsedField) -> [String] {
        if let head = scalar(field), head.hasPrefix("["), head.hasSuffix("]") {
            return splitFlowList(String(head.dropFirst().dropLast()))
        }
        return field.lines.compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("- ") else { return nil }
            let value = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            return unquote(value)
        }
    }

    /// 字面块(`|`/`|-` 头)或纯缩进文本；单行头标量退回标量。
    nonisolated static func literalOrScalar(_ field: ParsedField) -> String {
        let head = field.headLine
        if let colon = head.firstIndex(of: ":") {
            let headValue = String(head[head.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if headValue.hasPrefix("|") || headValue.hasPrefix(">") {
                let preserveTrailing = !headValue.hasSuffix("-")
                var body = stripIndent(field.lines).joined(separator: "\n")
                if preserveTrailing, !body.isEmpty {
                    body += "\n"
                }
                return body
            }
            if !headValue.isEmpty {
                return unquote(headValue)
            }
        }
        return stripIndent(field.lines).joined(separator: "\n")
    }

    nonisolated static func stripIndent(_ lines: [String]) -> [String] {
        let indents = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { $0.prefix(while: { $0 == " " }).count }
        let strip = indents.min() ?? 0
        return lines.map { line in
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                ""
            } else {
                String(line.dropFirst(min(strip, line.count)))
            }
        }
    }

    // MARK: 内部：编码原语

    /// 普通标量：需要时双引号；URL 等含 `:` 但不含 `: ` 的原样。
    nonisolated static func yamlScalar(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        let needsQuote =
            value.isEmpty || value != trimmed ||
            value.contains(": ") || value.hasSuffix(":") || value.contains(" #") ||
            value.contains("\n") || value.contains("\"") ||
            value.first.map { "!&*?|>@`\"'%#-".contains($0) } == true
        guard needsQuote else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    nonisolated static func yamlFlowList(_ items: [String]) -> String {
        let encoded = items.map { item in
            let needsQuote =
                item.isEmpty || item.contains(",") || item.contains("[") || item.contains("]") ||
                item.contains("\"") || item.trimmingCharacters(in: .whitespaces) != item ||
                item.contains(": ") || item.first.map { "!&*?|>@`\"'%#-".contains($0) } == true
            if needsQuote {
                let escaped = item
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                return "\"\(escaped)\""
            }
            return item
        }
        return "[\(encoded.joined(separator: ", "))]"
    }

    nonisolated static func literalBlock(_ key: String, _ text: String) -> [String] {
        var block = ["\(key): |-"]
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            block.append(line.isEmpty ? "" : "  \(line)")
        }
        // 去掉 split 产生的可能尾部空串
        while block.last == "" {
            block.removeLast()
        }
        return block
    }

    nonisolated static func body(normalized: String) -> String {
        var trimmed = normalized
        while trimmed.hasPrefix("\n") {
            trimmed.removeFirst()
        }
        if trimmed.isEmpty || trimmed.hasSuffix("\n") {
            return trimmed
        }
        return trimmed + "\n"
    }

    // MARK: 内部：小工具

    nonisolated static func unquote(_ value: String) -> String {
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            let inner = String(value.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            return String(value.dropFirst().dropLast())
                .replacingOccurrences(of: "''", with: "'")
        }
        return value
    }

    nonisolated static func splitFlowList(_ content: String) -> [String] {
        var items: [String] = []
        var current = ""
        var quote: Character?
        for char in content {
            if let active = quote {
                current.append(char)
                if char == active {
                    quote = nil
                }
                continue
            }
            switch char {
            case "\"", "'":
                quote = char
                current.append(char)
            case ",":
                let item = unquote(current.trimmingCharacters(in: .whitespaces))
                if !item.isEmpty {
                    items.append(item)
                }
                current = ""
            default:
                current.append(char)
            }
        }
        let item = unquote(current.trimmingCharacters(in: .whitespaces))
        if !item.isEmpty {
            items.append(item)
        }
        return items
    }

    nonisolated static func parseDate(_ raw: String) -> Date? {
        let trimmed = unquote(raw)
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: trimmed) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: trimmed) {
            return date
        }
        let day = DateFormatter()
        day.calendar = Calendar(identifier: .gregorian)
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = TimeZone(identifier: "UTC")
        day.dateFormat = "yyyy-MM-dd"
        return day.date(from: trimmed)
    }

    /// 按次构造（每次 export/save 才跑，开销可忽略；ISO8601DateFormatter 非 Sendable，不共享）。
    private nonisolated static func makeISO8601() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
