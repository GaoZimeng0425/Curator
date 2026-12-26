@testable import Curator
import XCTest

// MARK: - 正文切成摘要与原文、只换原文（形状照库里的存量条目）

final class BodySourceTests: XCTestCase {
    private let summary = "一句话:一句话\n简介:简介\n最近动态:近期更新\n为什么关注:原因"

    /// 摘要里有字段名不在册的行（「最近动态」）：按区块头切，后面的「为什么关注」不能丢。
    func testSplitKeepsTheWholeSummaryAboveTheBlock() {
        let parts = BodySource.split("\(summary)\n\n---\n\n## README\n\n说明\n\n---\n\n尾巴")

        XCTAssertEqual(parts.summary, summary)
        XCTAssertEqual(parts.header, "## README")
        XCTAssertEqual(parts.source, "## README\n\n说明\n\n---\n\n尾巴")
    }

    /// 微信文章整份是原文；文章中间恰好有「## README」小标题也不算区块。
    func testSplitTreatsAnArticleAsAllSource() {
        let article = "开头一段\n\n## README\n\n讲怎么写 README"
        let parts = BodySource.split(article)

        XCTAssertEqual(parts, BodySource.Parts(summary: "", header: nil, source: article))
    }

    func testSplitTreatsALoneSummaryAsHavingNoSource() {
        XCTAssertEqual(BodySource.split(summary), BodySource.Parts(summary: summary, header: nil, source: ""))
    }

    /// 重新抓的时候骨架只盖住会被换掉的原文：摘要里的行照旧显示，整份都是原文的什么都不留。
    func testKeptMarkdownIsOnlyTheSummary() {
        let kept = BodySource.keptMarkdown(of: "\(summary)\n\n---\n\n## README\n\n说明")

        XCTAssertTrue(kept.contains("最近动态"), kept)
        XCTAssertFalse(kept.contains("说明"), kept)
        XCTAssertEqual(BodySource.keptMarkdown(of: "整篇文章"), "")
    }

    func testMergeReplacesOnlyTheSource() {
        XCTAssertEqual(
            BodySource.merge("## README\n\n新", into: "\(summary)\n\n---\n\n## README\n\n旧"),
            "\(summary)\n\n---\n\n## README\n\n新"
        )
        XCTAssertEqual(BodySource.merge("新文章", into: "旧文章"), "新文章")
    }

    /// Product Hunt 的官网、话题、票数在产品页上抓不到：换简介时留着。
    func testMergeKeepsProductHuntFacts() {
        let facts = "- Tagline:一句\n- 官网(PH 跳转):https://x.y\n- 话题:Mac\n- 票数:73(2026-11-07 上榜)"

        XCTAssertEqual(
            BodySource.merge("## Product Hunt 介绍\n\n新简介", into: "\(summary)\n\n---\n\n## Product Hunt 介绍\n\n旧简介\n\n\(facts)"),
            "\(summary)\n\n---\n\n## Product Hunt 介绍\n\n新简介\n\n\(facts)"
        )
    }

    /// 区块对不上、或只有区块头没有内容：不能用，免得把整篇 README 换没。
    func testMergeRefusesWhatWouldLoseTheSource() {
        let body = "\(summary)\n\n---\n\n## README\n\n旧"

        XCTAssertNil(BodySource.merge("网页上认出来的一段话", into: body))
        XCTAssertNil(BodySource.merge("## README\n\n> GitHub 简介:x\n> a/b · ★ 1", into: body))
        XCTAssertNil(BodySource.merge("## README\n\n> GitHub 简介:x", into: "没有区块头的旧说明"))
        XCTAssertNil(BodySource.merge("  \n", into: "旧文章"))
    }
}
