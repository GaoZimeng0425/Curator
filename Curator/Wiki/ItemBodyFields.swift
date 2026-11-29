import Foundation

// MARK: - 正文结构化字段（方向 3「索引与规格」详情用）

/// 条目正文开头那几行「字段名:内容」（一句话 / 简介 / 亮点 / 定价 / 为什么关注）拆出来，详情用字段列表排版；
/// 其余正文原样交给 Markdown 渲染。顺带取规格格要的两个数：票数（Product Hunt 条目的原文段里）、定价（字段）。
///
/// 覆盖率（2026-11-26 实查 1196 条）：一句话 90%、简介 / 亮点 / 为什么关注 81%、票数 42%、定价 9%。
/// 只认正文开头连续的字段行——正文中间偶然出现的「亮点：」不算，免得把文章段落拆坏。
/// 只读、不改写 md（md 是事实来源）。
nonisolated enum ItemBodyFields {
    struct Field: Equatable, Sendable {
        let label: String
        let text: String
    }

    /// 规格格的一格：值大字、注小字
    struct Fact: Equatable, Sendable {
        let label: String
        let value: String
        let note: String?
    }

    struct Parsed: Equatable, Sendable {
        let fields: [Field]
        /// 去掉开头字段块（及其后的 `---` 分隔线）之后的正文；没有字段块时原样
        let remainder: String
        let votes: Fact?
        let pricing: Fact?
    }

    static let labels = ["一句话", "简介", "亮点", "定价", "为什么关注"]

    static func parse(_ body: String) -> Parsed {
        let lines = body.components(separatedBy: "\n")
        var fields: [Field] = []
        var index = 0
        while index < lines.count {
            let line = lines[index].trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                index += 1
                continue
            }
            guard let field = field(in: line) else { break }
            fields.append(field)
            index += 1
        }
        guard !fields.isEmpty else {
            return Parsed(fields: [], remainder: body, votes: votes(in: lines), pricing: nil)
        }
        var rest = Array(lines[index...])
        while let first = rest.first?.trimmingCharacters(in: .whitespaces), first.isEmpty || first == "---" {
            rest.removeFirst()
        }
        return Parsed(
            fields: fields,
            remainder: rest.joined(separator: "\n"),
            votes: votes(in: rest),
            pricing: fields.first { $0.label == "定价" }.map { pricing(from: $0.text) }
        )
    }

    // MARK: 拆行

    private static func field(in line: String) -> Field? {
        for label in labels where line.hasPrefix(label) {
            let after = line.dropFirst(label.count).drop { $0 == " " }
            guard let colon = after.first, colon == ":" || colon == "：" else { continue }
            let text = after.dropFirst().trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : Field(label: label, text: text)
        }
        return nil
    }

    /// 「- 票数:122(2026-11-24 上榜)」→ 值 122、注「2026-11-24 上榜」
    private static func votes(in lines: [String]) -> Fact? {
        for raw in lines {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("-") || line.hasPrefix("*") {
                line = line.dropFirst().trimmingCharacters(in: .whitespaces)
            }
            guard line.hasPrefix("票数") else { continue }
            let after = line.dropFirst("票数".count).drop { $0 == " " }
            guard let colon = after.first, colon == ":" || colon == "：" else { continue }
            let rest = after.dropFirst().trimmingCharacters(in: .whitespaces)
            let digits = rest.prefix { $0.isNumber || $0 == "," }
            guard !digits.isEmpty else { continue }
            return Fact(label: "票数", value: String(digits), note: parenthesized(in: String(rest.dropFirst(digits.count))))
        }
        return nil
    }

    /// 「Free(存 5 个 demo);付费未披露」→ 值 Free、注「存 5 个 demo」；没有括号时注取分隔符后的那截
    private static func pricing(from text: String) -> Fact {
        let separators: Set<Character> = ["(", "（", ";", "；", ",", "，"]
        let value = text.prefix { !separators.contains($0) }.trimmingCharacters(in: .whitespaces)
        let rest = String(text.dropFirst(value.count))
        var note = parenthesized(in: rest)
        if note == nil {
            let tail = rest.drop { separators.contains($0) || $0 == " " }.trimmingCharacters(in: .whitespaces)
            note = tail.isEmpty ? nil : tail
        }
        return Fact(label: "定价", value: value.isEmpty ? text : value, note: note)
    }

    private static func parenthesized(in text: String) -> String? {
        guard let open = text.firstIndex(where: { $0 == "(" || $0 == "（" }) else { return nil }
        let inside = text[text.index(after: open)...].prefix { $0 != ")" && $0 != "）" }
        let trimmed = inside.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }
}
