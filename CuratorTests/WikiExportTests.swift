@testable import Curator
import XCTest

// MARK: - 导出契约（SwiftData → 文件树，一次性）

//
// 临时目录 + 内存 SwiftData：数量核对、图片拷贝、星标/笔记映射、缺图容忍。
// 绝不触碰真实 ~/Library 或 ~/Documents。

@MainActor
final class WikiExportTests: XCTestCase {
    private var wikiRoot: URL!
    private var imageRoot: URL!
    private var imageStore: ImageStore!

    private let tinyPNG = Data(base64Encoded:
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "curator-wikiexport-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        wikiRoot = base.appending(path: "wiki", directoryHint: .isDirectory)
        imageRoot = base.appending(path: "images", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: imageRoot, withIntermediateDirectories: true)
        imageStore = ImageStore(rootURL: imageRoot, thumbnailGenerator: { _ in nil })
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: wikiRoot.deletingLastPathComponent())
    }

    func testExportMapsEverythingAndCopiesImages() throws {
        let store = ItemStore(inMemory: true)
        let captured = Date(timeIntervalSince1970: 1_770_000_000)

        // 1) 文章：带 url / 标签 / 描述 / 正文，星标+笔记挂 mark
        _ = try store.upsert(ItemDraft(
            type: .article, title: "Ghostty 评测", purpose: "GPU 终端体验",
            url: "https://example.com/ghostty-review", capturedAt: captured,
            tags: ["terminal", "review"], body: "# 正文\n\n原文\n"
        ))
        // 2) 设计图：带真实可解码图片
        let imageRef = try imageStore.store(tinyPNG, suggestedExt: "png")
        _ = try store.upsert(ItemDraft(
            type: .designImage, title: "玻璃拟态卡片", capturedAt: captured,
            tags: ["ui"], imageFileRef: imageRef
        ))
        // 3) 设计图：引用不存在 → imagesMissing，条目照常导出
        _ = try store.upsert(ItemDraft(
            type: .designImage, title: "丢失的图", capturedAt: captured,
            imageFileRef: "missing-\(UUID().uuidString).png"
        ))
        // 4) 技术栈：title-only + combo
        _ = try store.upsert(ItemDraft(
            type: .techStack, title: "SwiftUI", capturedAt: captured,
            comboItems: ["swift", "swiftui"]
        ))

        // 星标 + 多行笔记挂在文章的规范 key 上
        let snapshot = store.snapshot()
        let article = try XCTUnwrap(snapshot.entries.first { $0.title == "Ghostty 评测" })
        store.mark(article.canonicalKey, .favorite(true))
        store.mark(article.canonicalKey, .note("第一行\n第二行"))

        let report = try WikiExporter.run(root: wikiRoot, itemStore: store, imageStore: imageStore)

        XCTAssertEqual(report.exported, 4)
        XCTAssertEqual(report.skipped, 0)
        XCTAssertEqual(report.imagesCopied, 1)
        XCTAssertEqual(report.imagesMissing, 1)
        XCTAssertTrue(report.failures.isEmpty)

        // 回读文件树核对
        let scan = FileStore(root: wikiRoot).scan()
        XCTAssertEqual(scan.items.count, 4)
        XCTAssertTrue(scan.failures.isEmpty)

        let byTitle = Dictionary(uniqueKeysWithValues: scan.items.map { ($0.title, $0) })

        let exportedArticle = try XCTUnwrap(byTitle["Ghostty 评测"])
        XCTAssertEqual(exportedArticle.type, .article)
        XCTAssertEqual(exportedArticle.url, "https://example.com/ghostty-review")
        XCTAssertSetEqual(exportedArticle.tags, ["terminal", "review"])
        XCTAssertEqual(exportedArticle.starred, true)
        XCTAssertEqual(exportedArticle.note, "第一行\n第二行")
        XCTAssertEqual(exportedArticle.description, "GPU 终端体验")
        XCTAssertEqual(exportedArticle.source, .manual)
        XCTAssertTrue(exportedArticle.path.hasPrefix("_inbox/"))
        XCTAssertEqual(exportedArticle.id, WikiID.derive(from: article.canonicalKey))

        let exportedDesign = try XCTUnwrap(byTitle["玻璃拟态卡片"])
        XCTAssertEqual(exportedDesign.image, "images/\(exportedDesign.id).png")
        XCTAssertTrue(try FileManager.default.fileExists(
            atPath: wikiRoot.appending(path: XCTUnwrap(exportedDesign.image)).path
        ))

        let missingDesign = try XCTUnwrap(byTitle["丢失的图"])
        XCTAssertNil(missingDesign.image)

        let stack = try XCTUnwrap(byTitle["SwiftUI"])
        XCTAssertEqual(stack.combo, ["swift", "swiftui"])
        XCTAssertNil(stack.url)
    }

    func testMigrationOriginMapsToMigrationSource() throws {
        let store = ItemStore(inMemory: true)
        _ = try store.upsert(ItemDraft(
            type: .article, title: "日报条目", url: "https://example.com/report-item",
            capturedAt: Date(timeIntervalSince1970: 1_770_000_000), origin: .report
        ))
        let report = try WikiExporter.run(root: wikiRoot, itemStore: store, imageStore: imageStore)
        XCTAssertEqual(report.exported, 1)
        let scan = FileStore(root: wikiRoot).scan()
        XCTAssertEqual(scan.items.first?.source, .migration)
    }
}

private func XCTAssertSetEqual(_ a: [String], _ b: [String], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(Set(a), Set(b), file: file, line: line)
}
