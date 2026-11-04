@testable import Curator
import XCTest

// MARK: - 正文块级 Markdown 扫描口径（MarkdownBodyView 的解析半段）

/// MarkdownBlockParser 只做块级切分（标题/列表/围栏代码/引用/分隔线/段落），
/// 行内语义交给 AttributedString——这里锁块级口径，防止 README 渲染回退成纯文本。
final class MarkdownBlockParserTests: XCTestCase {
    func testHeadingLevelsAndSevenHashesFallBackToParagraph() {
        let blocks = MarkdownBlockParser.parse("# 一级\n\n### 三级\n\n####### 七个井号不是标题")
        XCTAssertEqual(blocks[0], .heading(level: 1, text: "一级"))
        XCTAssertEqual(blocks[1], .heading(level: 3, text: "三级"))
        guard case let .paragraph(seven) = blocks[2] else { return XCTFail("七个井号按段落兜底") }
        XCTAssertEqual(seven, "####### 七个井号不是标题")
    }

    func testBulletIndentAndOrderedMarkers() {
        let blocks = MarkdownBlockParser.parse("""
        - 顶层
          - 嵌套
        1. 第一
        2) 第二
        """)
        XCTAssertEqual(blocks.count, 2, "无序与有序各成一块")
        guard case let .bullet(items) = blocks[0] else { return XCTFail("应为无序列表") }
        XCTAssertEqual(items, [.init(text: "顶层", indent: 0), .init(text: "嵌套", indent: 1)])
        XCTAssertEqual(blocks[1], .ordered(items: ["第一", "第二"]))
    }

    func testFencedCodeKeepsLinesVerbatim() {
        let blocks = MarkdownBlockParser.parse("```swift\nlet a = 1\n- 不是列表\n# 不是标题\n```")
        XCTAssertEqual(blocks, [.code(language: "swift", lines: ["let a = 1", "- 不是列表", "# 不是标题"])])
    }

    func testUnclosedFenceStillProducesCodeBlock() {
        XCTAssertEqual(MarkdownBlockParser.parse("```\nabc"), [.code(language: nil, lines: ["abc"])])
    }

    func testDividerBeatsBulletAndQuoteCollects() {
        let blocks = MarkdownBlockParser.parse("---\n* * *\n> 引用\n- 列表")
        XCTAssertEqual(blocks[0], .divider)
        XCTAssertEqual(blocks[1], .divider, "* * * 是分隔线不是无序项")
        XCTAssertEqual(blocks[2], .quote("引用"))
        XCTAssertEqual(blocks[3], .bullet(items: [.init(text: "列表", indent: 0)]))
    }

    func testParagraphGroupingAcrossSoftLines() {
        let blocks = MarkdownBlockParser.parse("第一行\n第二行\n\n新段落")
        XCTAssertEqual(blocks, [.paragraph("第一行\n第二行"), .paragraph("新段落")])
    }
}
