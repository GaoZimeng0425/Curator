@testable import Curator
import XCTest

// MARK: - frontmatter 编解码契约

//
// 编码→解码 往返一致；解码宽容（块式列表/字面块/单引号）；未知键原样保留；
// 结构性坏文件明确报错（导出/扫描按 failures 计数呈现，不静默吞掉）。

final class WikiFrontmatterCodecTests: XCTestCase {
    private func fixtureItem() -> WikiItem {
        WikiItem(
            id: "a1b2c3d4",
            title: "Ghostty: 一个终端",
            url: "https://github.com/ghostty-org/ghostty",
            site: "github.com",
            type: .product,
            tags: ["terminal", "swift"],
            starred: true,
            created: Date(timeIntervalSince1970: 1_770_000_000),
            source: .extension,
            description: "快, 原生, GPU 加速",
            image: "images/a1b2c3d4.png",
            combo: ["swift", "gpu"],
            note: "第一行\n第二行: 带冒号\n\n第四行",
            body: "# 正文\n\n原文原样保留\n"
        )
    }

    func testEncodeDecodeRoundTrip() throws {
        let item = fixtureItem()
        let text = FrontmatterCodec.encode(item)
        let decoded = try FrontmatterCodec.decode(text, path: "_inbox/x.md")
        var expected = item
        expected.path = "_inbox/x.md"
        XCTAssertEqual(decoded, expected)
    }

    func testBodyWithoutTrailingNewlineGetsOne() throws {
        var item = fixtureItem()
        item.body = "没有尾换行"
        let text = FrontmatterCodec.encode(item)
        XCTAssertTrue(text.hasSuffix("\n"))
        let decoded = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(decoded.body, "没有尾换行\n")
    }

    func testUnknownKeysSurviveRoundTrip() throws {
        var item = fixtureItem()
        item.extra = [
            FrontmatterExtra(lines: ["agent_status: 整理中"]),
            FrontmatterExtra(lines: ["agent_hint: |", "  第二行"]),
        ]
        let text = FrontmatterCodec.encode(item)
        XCTAssertTrue(text.contains("agent_status: 整理中"))
        let decoded = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(decoded.extra, item.extra)
    }

    func testBlockStyleTagsDecode() throws {
        let text = """
        ---
        id: deadbeef
        title: 块式列表
        type: article
        tags:
          - alpha
          - beta
        created: 2026-11-04T00:00:00Z
        ---
        正文
        """
        let item = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(item.tags, ["alpha", "beta"])
    }

    func testQuotedScalarsDecode() throws {
        let text = """
        ---
        id: deadbeef
        title: "带: 冒号的标题"
        url: "https://example.com/a:b"
        type: article
        created: 2026-11-04
        ---
        """
        let item = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(item.title, "带: 冒号的标题")
        XCTAssertEqual(item.url, "https://example.com/a:b")
        XCTAssertEqual(item.created, Date(timeIntervalSince1970: 1_793_750_400))
    }

    func testMissingRequiredFieldThrows() {
        XCTAssertThrowsError(try FrontmatterCodec.decode("---\ntitle: 没有 id\n---\n", path: "x.md")) {
            XCTAssertEqual($0 as? FrontmatterCodec.CodecError, .missingField("id"))
        }
        XCTAssertThrowsError(try FrontmatterCodec.decode("---\nid: x\n---\n", path: "x.md")) {
            XCTAssertEqual($0 as? FrontmatterCodec.CodecError, .missingField("title"))
        }
    }

    func testUnknownTypeThrows() {
        let text = """
        ---
        id: deadbeef
        title: t
        type: wizard
        created: 2026-11-04T00:00:00Z
        ---
        """
        XCTAssertThrowsError(try FrontmatterCodec.decode(text, path: "x.md")) {
            guard case let .invalidValue(key, _) = $0 as? FrontmatterCodec.CodecError else {
                return XCTFail("应报 invalidValue,得到 \($0)")
            }
            XCTAssertEqual(key, "type")
        }
    }

    func testMissingFrontmatterThrows() {
        XCTAssertThrowsError(try FrontmatterCodec.decode("没有头\n", path: "x.md")) {
            XCTAssertEqual($0 as? FrontmatterCodec.CodecError, .missingFrontmatter)
        }
    }

    func testNoteLiteralBlockRoundTripPreservesContent() throws {
        var item = fixtureItem()
        item.note = "纯文本一行"
        let text = FrontmatterCodec.encode(item)
        let decoded = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(decoded.note, "纯文本一行")
    }
}
