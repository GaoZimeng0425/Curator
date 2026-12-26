import Foundation

// MARK: - 正文里哪些是抓来的原文、哪些是后来写的摘要（重新收集只换原文）

//
// 2026-12-26 用户：「已经有正文的可以重新拉取」。库里的正文有三种形状（同日实查 1613 条）：
// - GitHub / Product Hunt（1476 条）：摘要、`---`、「## README」或「## Product Hunt 介绍」区块；
// - 只有摘要、没有原文（37 条）；
// - 整份都是抓来的全文（微信文章等 76 条）。
// 摘要的边界按区块头和 `---` 切，不按字段名切：摘要里有「最近动态」这类 ItemBodyFields 不认的行。

nonisolated enum BodySource {
    static let readmeHeader = "## README"
    static let productHuntHeader = "## Product Hunt 介绍"
    /// Product Hunt 区块里随上榜清单记下的几行，产品页上抓不到
    private static let productHuntFacts = ["Tagline", "官网", "话题", "票数"]

    struct Parts: Equatable, Sendable {
        /// 顶部的摘要，不含结尾的 `---`；没有就是空串
        let summary: String
        /// 原文是哪一种区块；nil = 不是区块
        let header: String?
        /// 抓来的原文（带区块头）
        let source: String
    }

    static func split(_ body: String) -> Parts {
        let lines = body.components(separatedBy: "\n")
        if let index = blockStart(in: lines) {
            return Parts(
                summary: summary(lines[..<index]),
                header: lines[index].trimmingCharacters(in: .whitespaces),
                source: joined(lines[index...])
            )
        }
        guard !ItemBodyFields.parse(body).fields.isEmpty else {
            return Parts(summary: "", header: nil, source: joined(lines[...]))
        }
        guard let rule = lines.firstIndex(where: isRule) else {
            return Parts(summary: summary(lines[...]), header: nil, source: "")
        }
        return Parts(summary: summary(lines[..<rule]), header: nil, source: joined(lines[(rule + 1)...]))
    }

    /// 用新抓到的换掉原文，摘要留着。nil = 抓到的不能用：区块对不上，或只有区块头没有内容
    /// （README 没取到时 GitHub 区块只剩简介与星数两行，拿它换会把整篇 README 换没）。
    static func merge(_ fetched: String, into body: String) -> String? {
        let old = split(body)
        var source = fetched.trimmingCharacters(in: .whitespacesAndNewlines)
        let fetchedHeader = header(of: source)
        guard !source.isEmpty, old.header == nil || old.header == fetchedHeader, fetchedHeader == nil || hasContent(block: source) else { return nil }
        if old.header == productHuntHeader {
            let facts = old.source.components(separatedBy: "\n").filter(isProductHuntFact)
            source = ([source] + (facts.isEmpty ? [] : [facts.joined(separator: "\n")])).joined(separator: "\n\n")
        }
        return old.summary.isEmpty ? source : "\(old.summary)\n\n---\n\n\(source)"
    }

    /// 重新抓的时候照旧显示的那部分：摘要里没进字段列表的几行；整份都是原文的没有
    static func keptMarkdown(of body: String) -> String {
        ItemBodyFields.parse(split(body).summary).remainder.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 开头是哪一种区块
    static func header(of text: String) -> String? {
        let first = text.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
        return [readmeHeader, productHuntHeader].first { $0 == first }
    }

    // MARK: 拆行

    /// 区块头要么在最前面，要么紧跟在 `---` 后面；文章中间恰好有个「## README」小标题的不算
    private static func blockStart(in lines: [String]) -> Int? {
        lines.indices.first { index in
            guard header(of: lines[index]) != nil else { return false }
            let previous = lines[..<index].last { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            return previous.map(isRule) ?? true
        }
    }

    private static func isRule(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces) == "---"
    }

    private static func summary(_ lines: ArraySlice<String>) -> String {
        let end = lines.lastIndex { !isRule($0) && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return end.map { joined(lines[lines.startIndex ... $0]) } ?? ""
    }

    private static func joined(_ lines: ArraySlice<String>) -> String {
        lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 区块头之外，还有不是空行、也不是引文的内容
    private static func hasContent(block: String) -> Bool {
        block.components(separatedBy: "\n").dropFirst().contains { line in
            let text = line.trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && !text.hasPrefix(">")
        }
    }

    private static func isProductHuntFact(_ line: String) -> Bool {
        productHuntFacts.contains { line.hasPrefix("- \($0)") }
    }
}

/// 抓到了新的原文、等用户点头才换的一条
nonisolated struct BodyReplacement: Equatable, Identifiable, Sendable {
    /// 条目编号
    let id: String
    let title: String
    let fetched: String
    let oldLength: Int
    let newLength: Int
    let keepsSummary: Bool

    init(item: WikiItem, fetched: String, merged: String) {
        let old = BodySource.split(item.body)
        id = item.id
        title = item.title
        self.fetched = fetched
        oldLength = old.source.count
        newLength = BodySource.split(merged).source.count
        keepsSummary = !old.summary.isEmpty
    }
}
