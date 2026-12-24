@testable import Curator
import XCTest

// MARK: - 文件树存储契约

//
// 只操作临时目录：create/scan/update/move 往返一致；解析坏文件跳过并计入 failures；
// 相对路径拒绝逃逸（`..` / 绝对路径）。不测 delete（trashItem 会落真实废纸篓，排除副作用）。

final class WikiFileStoreTests: XCTestCase {
    private var root: URL!
    private var store: FileStore!

    override func setUpWithError() throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "curator-wikistore-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        root = dir
        store = FileStore(root: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func sampleItem(title: String = "Ghostty", id: String = "a1b2c3d4") -> WikiItem {
        WikiItem(
            id: id, title: title, url: "https://github.com/ghostty-org/ghostty",
            site: "github.com", type: .product, tags: ["terminal"],
            created: Date(timeIntervalSince1970: 1_770_000_000),
            source: .extension, description: "GPU 终端", body: "正文\n"
        )
    }

    func testEnsureLayoutCreatesInboxAndImages() throws {
        try store.ensureLayout()
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.inboxURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.imagesURL.path))
    }

    func testCreateAssignsPathAndFileRoundTrips() throws {
        let created = try store.create(sampleItem())
        XCTAssertTrue(created.path.hasPrefix("_inbox/"))
        XCTAssertTrue(created.path.hasSuffix("-a1b2c3d4.md"))
        let loaded = try store.load(relativePath: created.path)
        XCTAssertEqual(loaded.id, created.id)
        XCTAssertEqual(loaded.title, "Ghostty")
        XCTAssertEqual(loaded.url, "https://github.com/ghostty-org/ghostty")
    }

    /// 同一个编号有两个文件：只列已归位的那一份（哪怕「待整理」那份更新），多出来的如实记下、文件不动
    func testScanListsOneItemPerIDAndReportsTheExtraFile() throws {
        let sorted = try store.create(sampleItem(), preferredDirectory: "开发/工具")
        var later = sampleItem()
        later.created = Date(timeIntervalSince1970: 1_780_000_000)
        let leftover = try store.create(later)

        let result = store.scan()

        XCTAssertEqual(result.items.map(\.path), [sorted.path])
        XCTAssertEqual(result.failures.map(\.path), [leftover.path])
        XCTAssertTrue(result.failures[0].reason.contains(sorted.path), "说清和哪一份重复")
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appending(path: leftover.path).path), "不替人删")
    }

    /// 两份都归过位：认收录时间晚的
    func testScanPrefersTheLaterOfTwoSortedCopies() throws {
        _ = try store.create(sampleItem(), preferredDirectory: "开发/工具")
        var later = sampleItem()
        later.created = Date(timeIntervalSince1970: 1_780_000_000)
        let newer = try store.create(later, preferredDirectory: "应用/macOS")

        let result = store.scan()

        XCTAssertEqual(result.items.map(\.path), [newer.path])
        XCTAssertEqual(result.failures.count, 1)
    }

    /// 来源列表的文件夹不是条目：扫描整个跳过，条目也挪不进去
    func testSourceListsAreNotItems() throws {
        let item = try store.create(sampleItem())
        try store.writeSourceList(Data("{}".utf8), named: "dia.json")
        try "随手放的".write(to: store.sourcesURL.appending(path: "readme.md"), atomically: true, encoding: .utf8)

        let result = store.scan()

        XCTAssertEqual(result.items.map(\.id), [item.id])
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(store.readSourceList(named: "dia.json"), Data("{}".utf8))
        XCTAssertNil(store.readSourceList(named: "github.json"))
        XCTAssertThrowsError(try store.move(item, toDirectory: "_sources/收藏")) {
            XCTAssertEqual($0 as? FileStoreError, .unsafePath("_sources/收藏"))
        }
    }

    func testScanCollectsFailuresWithoutLosingGoodItems() throws {
        _ = try store.create(sampleItem())
        try "这不是 frontmatter".write(
            to: store.inboxURL.appending(path: "broken-deadbeef.md"),
            atomically: true, encoding: .utf8
        )
        let result = store.scan()
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertTrue(result.failures[0].path.contains("broken-deadbeef.md"))
    }

    func testUpdateOverwritesInPlace() throws {
        var created = try store.create(sampleItem())
        created.note = "改后的笔记"
        created.tags = ["terminal", "gpu"]
        _ = try store.update(created)
        let loaded = try store.load(relativePath: created.path)
        XCTAssertEqual(loaded.note, "改后的笔记")
        XCTAssertEqual(loaded.tags, ["terminal", "gpu"])
    }

    func testMoveCreatesDestinationAndKeepsIdentity() throws {
        let created = try store.create(sampleItem())
        let moved = try store.move(created, toDirectory: "开发/工具/终端")
        XCTAssertEqual(moved.path, "开发/工具/终端/\(URL(fileURLWithPath: created.path).lastPathComponent)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: created.path).path))
        let loaded = try store.load(relativePath: moved.path)
        XCTAssertEqual(loaded.id, created.id)
    }

    func testMoveRejectsUnsafeDirectory() throws {
        let created = try store.create(sampleItem())
        XCTAssertThrowsError(try store.move(created, toDirectory: "../escape")) {
            XCTAssertEqual($0 as? FileStoreError, .unsafePath("../escape"))
        }
    }

    func testLoadRejectsUnsafePath() {
        XCTAssertThrowsError(try store.load(relativePath: "../outside.md")) {
            XCTAssertEqual($0 as? FileStoreError, .unsafePath("../outside.md"))
        }
        XCTAssertThrowsError(try store.load(relativePath: "/etc/passwd")) {
            XCTAssertEqual($0 as? FileStoreError, .unsafePath("/etc/passwd"))
        }
    }

    func testImportImageCopiesIntoImagesDir() throws {
        let source = root.appending(path: "source.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: source)
        let rel = try store.importImage(from: source, id: "deadbeef", fileExtension: "png")
        XCTAssertEqual(rel, "images/deadbeef.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.imagesURL.appending(path: "deadbeef.png").path))
        // 白名单外扩展名归一 .bin
        let weird = try store.importImage(from: source, id: "deadbee0", fileExtension: "sh")
        XCTAssertEqual(weird, "images/deadbee0.bin")
    }

    func testUpdateRejectsMissingPath() {
        var item = sampleItem()
        item.path = ""
        XCTAssertThrowsError(try store.update(item)) {
            XCTAssertEqual($0 as? FileStoreError, .missingPath)
        }
    }

    /// 界面弹窗取 localizedDescription：三种错误都要是带得出细节的中文，
    /// 而不是桥接后的「(Curator.FileStoreError error N.)」
    func testErrorDescriptionsAreHumanReadable() {
        XCTAssertTrue(FileStoreError.notFound("_inbox/a-1b2c3d4.md").localizedDescription.contains("_inbox/a-1b2c3d4.md"))
        XCTAssertTrue(FileStoreError.missingPath.localizedDescription.contains("文件路径"))
        XCTAssertTrue(FileStoreError.unsafePath("../x").localizedDescription.contains("../x"))
        XCTAssertFalse(FileStoreError.notFound("x.md").localizedDescription.contains("FileStoreError"))
    }
}
