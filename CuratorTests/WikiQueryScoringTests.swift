@testable import Curator
import XCTest

// MARK: - 搜索口径：多词 AND · 字段加权 · 分高在前

/// 「tui harness」这类多词问法靠 agent 拆词，但要一次查准就得 AND + 打分——
/// 这里锁死：拆词、每词必须命中、每词取最高字段计分、排序稳定。
final class WikiQueryScoringTests: XCTestCase {
    private func makeItem(
        _ title: String,
        description: String? = nil,
        tags: [String] = [],
        url: String? = nil,
        starred: Bool = false,
        body: String = "",
        path: String = "开发/a.md"
    ) -> WikiItem {
        WikiItem(
            id: title,
            title: title,
            url: url,
            type: .product,
            tags: tags,
            starred: starred,
            created: .now,
            description: description,
            body: body,
            path: path
        )
    }

    func testTermsSplitLowercasedAndDropEmpty() {
        XCTAssertEqual(WikiQuery.terms(of: "  TUI   harness "), ["tui", "harness"])
        XCTAssertEqual(WikiQuery.terms(of: "终端复用"), ["终端复用"], "CJK 词组是一个词=一个子串")
        XCTAssertEqual(WikiQuery.terms(of: "   "), [])
    }

    func testMultiTermIsAND_notPhrase() {
        let item = makeItem("uncut", description: "编码代理 harness", body: "很棒的 tui")
        XCTAssertNotNil(WikiQuery.score(item, terms: ["tui", "harness"]), "两词分别命中 → AND 过")
        XCTAssertNil(WikiQuery.score(item, terms: ["tui", "harness", "照片"]), "任一词未命中 → 整条不过")
        XCTAssertNil(WikiQuery.score(item, terms: ["tui harness"]), "连续子串不再是唯一口径，词组未命中即不过")
    }

    func testFieldWeightsTitleBeatsTagBeatsBody() {
        XCTAssertEqual(WikiQuery.bestField(makeItem("tui 工具"), term: "tui"), .title)
        XCTAssertEqual(WikiQuery.bestField(makeItem("x", tags: ["tui"]), term: "tui"), .tag)
        XCTAssertEqual(WikiQuery.bestField(makeItem("x", body: "a tui b"), term: "tui"), .body)
        // 一词命中多字段只取最高：标题+正文 → 标题
        XCTAssertEqual(WikiQuery.bestField(makeItem("tui", body: "tui"), term: "tui"), .title)
        // 每词取最高后求和：标题 100 + 正文 10 = 110
        let item = makeItem("harness 工具", body: "正文提到 tui")
        XCTAssertEqual(WikiQuery.score(item, terms: ["tui", "harness"]), 110)
    }

    func testFilteredSortsByScoreThenKeepsOriginalOrder() {
        let onlyBody = makeItem("甲", body: "tui 与 harness 都在正文里") // 10+10
        let titleHit = makeItem("乙 harness", body: "也谈 tui") // 100+10
        let tagHit = makeItem("丙", description: "harness 简介", tags: ["tui"]) // 60+30
        let sameScoreOlder = makeItem("丁", body: "harness 与 tui") // 10+10
        let noHit = makeItem("戊", description: "完全无关")
        let scoped = [onlyBody, titleHit, tagHit, sameScoreOlder, noHit]

        let result = WikiQuery.filtered(scoped, scope: .all, query: "tui harness")
        // 未命中剔除；分高在前（110 > 90 > 20）；同分保持原序（甲在丁前）
        XCTAssertEqual(result.map(\.id), ["乙 harness", "丙", "甲", "丁"])
    }

    func testEmptyQueryKeepsScopeOnlyUnsorted() {
        let a = makeItem("甲")
        let b = makeItem("乙", starred: true)
        let items = [a, b]
        XCTAssertEqual(WikiQuery.filtered(items, scope: .all, query: "  ").map(\.id), ["甲", "乙"], "空查询不限")
        XCTAssertEqual(WikiQuery.filtered(items, scope: .starred, query: "").map(\.id), ["乙"])
    }

    func testSearchMatchesLegacyBool() {
        XCTAssertTrue(WikiQuery.searchMatches(makeItem("tui x"), query: "TUI"))
        XCTAssertFalse(WikiQuery.searchMatches(makeItem("x"), query: "tui harness"))
    }
}
