@testable import Curator
import XCTest

// MARK: - 收录判重：同一个链接不管怎么撞上，库里只有一条

//
// 2026-12-24 用户：「为什么会有编号重复? 这个根因, 也要修复」。库里有 6 条各存了两份：
// 「待整理」里一份、已归位一份，内容相同，已归位的那份收录时间晚 3 到 8 分钟。

@MainActor
final class WikiCaptureServiceDuplicateTests: XCTestCase {
    /// 第一次抓取卡住，直到 release()；之后的立刻返回
    private final class FirstCallHangs: MetadataFetching {
        private(set) var calls = 0
        private var hanging: CheckedContinuation<Void, Never>?

        func fetch(_: URL) async throws -> FetchedMetadata {
            calls += 1
            if calls == 1 {
                await withCheckedContinuation { hanging = $0 }
            }
            return FetchedMetadata(title: "Furl", siteName: "producthunt.com", faviconData: nil)
        }

        func release() {
            hanging?.resume()
            hanging = nil
        }
    }

    private let link = "https://www.producthunt.com/products/furl"
    private var root: URL!

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-capture-duplicate-\(UUID().uuidString)", directoryHint: .isDirectory)
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            try? FileManager.default.removeItem(at: root)
        }
        try await super.tearDown()
    }

    /// 第一次收录卡在抓网页上，重发的第二次先进库并归了位；第一次这才抓完——不能在「待整理」里再写一份
    func testSlowFirstCaptureDoesNotLeaveASecondCopy() async throws {
        let library = WikiLibrary(root: root)
        let fetcher = FirstCallHangs()
        let service = WikiCaptureService(library: library, fetcher: fetcher)
        let payload = CapturePayload(source: .url, value: link)

        let slow = Task { try await service.submit(payload) }
        for _ in 0 ..< 1000 where fetcher.calls == 0 {
            await Task.yield()
        }
        XCTAssertEqual(fetcher.calls, 1, "摆布置：第一次已经卡在抓取上")

        guard case let .created(saved, _) = try await service.submit(payload) else {
            fetcher.release()
            return XCTFail("第二次应建条目")
        }
        let sorted = try library.move(id: saved.id, toDirectory: "应用/macOS")
        fetcher.release()

        guard case let .existing(found) = try await slow.value else { return XCTFail("第一次应认出已在库") }
        XCTAssertEqual(found.path, sorted.path)
        XCTAssertEqual(library.items.map(\.path), [sorted.path])
        let onDisk = FileStore(root: root).scan()
        XCTAssertEqual(onDisk.items.map(\.path), [sorted.path])
        XCTAssertTrue(onDisk.failures.isEmpty, "盘上也没有第二份")
    }

    /// 应用刚启动、还没读过盘就来了收录：要认得出盘上已有的
    func testCaptureBeforeTheFirstReadStillFindsExistingItems() async throws {
        let id = WikiID.derive(from: URLNormalizer.key(link))
        let sorted = try FileStore(root: root).create(
            WikiItem(id: id, title: "Furl", url: link, type: .product),
            preferredDirectory: "应用/macOS"
        )
        let library = WikiLibrary(root: root)
        XCTAssertFalse(library.hasLoaded, "摆布置：还没读过盘")
        let fetcher = FirstCallHangs()
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        guard case let .existing(found) = try await service.submit(CapturePayload(source: .url, value: link)) else {
            return XCTFail("应认出已在库")
        }

        XCTAssertEqual(found.path, sorted.path)
        XCTAssertEqual(fetcher.calls, 0, "已在库就不必抓网页")
    }

    /// 总闸：不管从哪条路来，库都不收编号相同的第二条
    func testLibraryRefusesASecondItemWithTheSameID() throws {
        let library = WikiLibrary(root: root)
        let first = try library.create(WikiItem(id: "a1b2c3d4", title: "Furl", url: link, type: .product), preferredDirectory: "应用")

        XCTAssertThrowsError(try library.create(WikiItem(id: "a1b2c3d4", title: "Furl", url: link, type: .product))) {
            XCTAssertEqual($0 as? FileStoreError, .duplicate(first.path))
        }

        XCTAssertEqual(library.items.count, 1)
        XCTAssertTrue(FileStore(root: root).scan().failures.isEmpty)
    }
}
