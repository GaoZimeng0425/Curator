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

// MARK: - status 四段（R2）

extension WikiFrontmatterCodecTests {
    func testStatusRoundTrip() throws {
        let item = WikiItem(
            id: "a1b2c3d4", title: "Rippled", type: .product, created: Date(timeIntervalSince1970: 1_760_000_000),
            status: .using
        )
        let text = FrontmatterCodec.encode(item)
        XCTAssertTrue(text.contains("status: using"))
        let decoded = try FrontmatterCodec.decode(text, path: "开发/数据库/rippled-a1b2c3d4.md")
        XCTAssertEqual(decoded.status, .using)
    }

    func testUnknownStatusSurvivesRoundTrip() throws {
        let raw = """
        ---
        id: a1b2c3d4
        title: Something
        type: product
        starred: false
        status: crystallizing
        created: 2026-11-05T07:20:11Z
        source: manual
        ---
        body text
        """
        let decoded = try FrontmatterCodec.decode(raw, path: "_inbox/x-a1b2c3d4.md")
        XCTAssertNil(decoded.status) // 未知值容忍为 nil
        let reEncoded = FrontmatterCodec.encode(decoded)
        XCTAssertTrue(reEncoded.contains("status: crystallizing"), "未知键原文保留，不丢数据")
    }

    func testStatusAbsentDecodesAsNil() throws {
        let item = WikiItem(
            id: "a1b2c3d4", title: "No Status", type: .article, created: Date(timeIntervalSince1970: 1_760_000_000)
        )
        let text = FrontmatterCodec.encode(item)
        XCTAssertFalse(text.contains("status:"))
        let decoded = try FrontmatterCodec.decode(text, path: "x/a1b2c3d4.md")
        XCTAssertNil(decoded.status)
    }
}

// MARK: - Proposal 存储（agent 建议归位）

final class PendingProposalStoreTests: XCTestCase {
    private func fixtureStore() -> (PendingProposalStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "pending-proposals-\\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (PendingProposalStore(fileURL: dir.appending(path: "pending.jsonl")), dir)
    }

    func testAddAndLoadRoundTrip() throws {
        let (store, dir) = fixtureStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        try store.add(id: "a1b2c3d4", destDir: "开发/数据库", reason: "XRP Ledger 节点")
        try store.add(id: "e5f6a7b8", destDir: "应用/macOS", reason: "菜单栏工具")
        let proposals = store.load()
        XCTAssertEqual(proposals.count, 2)
        XCTAssertEqual(proposals[0].destDir, "开发/数据库")
        XCTAssertEqual(proposals[1].reason, "菜单栏工具")
    }

    func testCorruptLinesAreSkipped() throws {
        let (store, dir) = fixtureStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let good = #"{"id":"a1b2c3d4","destDir":"开发","reason":"x","proposedAt":"2026-11-05T08:00:00Z"}"#
        try ("garbage line\n" + good + "\n{broken").write(
            to: dir.appending(path: "pending.jsonl"), atomically: true, encoding: .utf8
        )
        let proposals = store.load()
        XCTAssertEqual(proposals.count, 1)
        XCTAssertEqual(proposals[0].id, "a1b2c3d4")
    }

    func testRemoveDropsMatchingId() throws {
        let (store, dir) = fixtureStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        try store.add(id: "a1b2c3d4", destDir: "开发/数据库", reason: "")
        try store.add(id: "e5f6a7b8", destDir: "应用/macOS", reason: "")
        try store.remove(id: "a1b2c3d4")
        XCTAssertEqual(store.load().map(\.id), ["e5f6a7b8"])
    }
}

// MARK: - 封面字段（cover：远程图片地址，MCP 写入、网格卡片优先使用）

final class WikiFrontmatterCoverTests: XCTestCase {
    func testCoverRoundTrips() throws {
        let item = WikiItem(
            id: "a1b2c3d4",
            title: "Ghostty",
            type: .product,
            created: Date(timeIntervalSince1970: 1_770_000_000),
            cover: "https://example.com/og.png"
        )
        let text = FrontmatterCodec.encode(item)
        XCTAssertTrue(text.contains("cover: https://example.com/og.png"), text)
        let decoded = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(decoded.cover, "https://example.com/og.png")
        XCTAssertTrue(decoded.extra.isEmpty, "cover 是已知键，不应落入 extra")
    }

    func testMissingCoverIsNilAndNotWritten() throws {
        let item = WikiItem(id: "a1b2c3d4", title: "无封面", type: .product)
        let text = FrontmatterCodec.encode(item)
        XCTAssertFalse(text.contains("cover:"))
        XCTAssertNil(try FrontmatterCodec.decode(text, path: "x.md").cover)
    }
}

// MARK: - 视频字段（author/duration：契约 C1，cover 之后、combo 之前）

final class WikiFrontmatterVideoFieldTests: XCTestCase {
    func testAuthorDurationRoundTripInPinnedKeyOrder() throws {
        var item = WikiItem(
            id: "a1b2c3d4",
            title: "【MV】示例",
            type: .videoLink,
            created: Date(timeIntervalSince1970: 1_770_000_000),
            cover: "https://i0.hdslb.com/bfs/archive/cover.jpg",
            combo: ["mv"]
        )
        item.author = "某 UP 主"
        item.duration = 3671
        let text = FrontmatterCodec.encode(item)
        // 键序钉死（契约 C1 known_order_insert）：cover 之后、combo 之前
        func lineIndex(of prefix: String) -> Int? {
            text.components(separatedBy: "\n").firstIndex { $0.hasPrefix(prefix) }
        }
        let coverLine = try XCTUnwrap(lineIndex(of: "cover:"), text)
        let authorLine = try XCTUnwrap(lineIndex(of: "author:"), text)
        let durationLine = try XCTUnwrap(lineIndex(of: "duration:"), text)
        let comboLine = try XCTUnwrap(lineIndex(of: "combo:"), text)
        XCTAssertLessThan(coverLine, authorLine)
        XCTAssertLessThan(authorLine, durationLine)
        XCTAssertLessThan(durationLine, comboLine)
        XCTAssertTrue(text.contains("duration: 3671"), text)
        let decoded = try FrontmatterCodec.decode(text, path: "x.md")
        XCTAssertEqual(decoded.author, "某 UP 主")
        XCTAssertEqual(decoded.duration, 3671)
        XCTAssertEqual(decoded.durationLabel, "1:01:11")
    }

    func testLegacyFilesWithoutAuthorDurationDecodeAsNil() throws {
        // 旧档缺键（契约 C1 compatibility）与非数字 duration（NFR-S4 容忍）都解为 nil
        let raw = """
        ---
        id: a1b2c3d4
        title: 存量条目
        type: videoLink
        created: 2026-11-01T00:00:00Z
        duration: notanumber
        ---
        """
        let item = try FrontmatterCodec.decode(raw, path: "x.md")
        XCTAssertNil(item.author)
        XCTAssertNil(item.duration)
        XCTAssertNil(item.durationLabel)
    }
}
