@testable import Curator
import XCTest

// MARK: - 正文结构化字段（2026-11-26 方向 3「索引与规格」详情）

/// 只认正文开头连续的「字段名:内容」行；其余正文原样留给 Markdown 渲染；
/// 规格格的票数来自 Product Hunt 原文段，定价来自字段。
final class ItemBodyFieldsTests: XCTestCase {
    private let productBody = """
    一句话:一行提示词让编码代理出 demo 视频,122 票。
    简介:代码不离机;全端客户端。
    亮点:把「一条好 demo 要几小时」压成一行。
    定价:Free(存 5 个 demo);付费未披露
    为什么关注:vibecoding 发布流的最后一环。

    ---

    ## Product Hunt 介绍

    Most features ship without a demo video.

    - Tagline:AI-recorded demos
    - 票数:122(2026-11-24 上榜)
    """

    func testProductBodySplitsIntoFieldsAndRemainder() {
        let parsed = ItemBodyFields.parse(productBody)
        XCTAssertEqual(parsed.fields.map(\.label), ["一句话", "简介", "亮点", "定价", "为什么关注"])
        XCTAssertEqual(parsed.fields.first?.text, "一行提示词让编码代理出 demo 视频,122 票。")
        XCTAssertTrue(parsed.remainder.hasPrefix("## Product Hunt 介绍"), "字段块之后的 --- 分隔线一并去掉")
        XCTAssertFalse(parsed.remainder.contains("一句话"))
    }

    func testVotesAndPricingFeedSpecCells() {
        let parsed = ItemBodyFields.parse(productBody)
        XCTAssertEqual(parsed.votes, ItemBodyFields.Fact(label: "票数", value: "122", note: "2026-11-24 上榜"))
        XCTAssertEqual(parsed.pricing, ItemBodyFields.Fact(label: "定价", value: "Free", note: "存 5 个 demo"))
    }

    func testBodyWithoutFieldsStaysUntouched() {
        let article = "**Anthropic 近期发布了一篇技术文章**\n\n## 一、为什么需要记忆\n\n亮点:这一行在正文中间，不算字段。"
        let parsed = ItemBodyFields.parse(article)
        XCTAssertTrue(parsed.fields.isEmpty)
        XCTAssertEqual(parsed.remainder, article)
        XCTAssertNil(parsed.votes)
        XCTAssertNil(parsed.pricing)
    }

    func testFullWidthColonAndPricingWithoutParentheses() {
        let parsed = ItemBodyFields.parse("一句话：本地优先的笔记。\n定价：免费；高级版另计\n\n正文第一段。")
        XCTAssertEqual(parsed.fields.map(\.label), ["一句话", "定价"])
        XCTAssertEqual(parsed.pricing, ItemBodyFields.Fact(label: "定价", value: "免费", note: "高级版另计"))
        XCTAssertEqual(parsed.remainder, "正文第一段。")
    }

    func testFieldBlockStopsAtFirstOrdinaryLine() {
        let parsed = ItemBodyFields.parse("一句话:A\n普通一段\n亮点:不应被收进字段")
        XCTAssertEqual(parsed.fields.map(\.label), ["一句话"])
        XCTAssertEqual(parsed.remainder, "普通一段\n亮点:不应被收进字段")
    }
}
