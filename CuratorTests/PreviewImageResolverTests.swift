@testable import Curator
import XCTest

// MARK: - 卡片图源解析契约

//
// 图源优先级：本地图片 > 封面 > 页面；页面 → 图片地址落盘记录（第二个实例不再出网）；
// 页面无声明 / 抓取失败记空，TTL 内不再出网。临时目录 + 桩抓取器，零真实网络。

private final nonisolated class StubPageFetcher: PreviewPageFetching, @unchecked Sendable {
    enum Reply {
        case found(URL)
        case noDeclaration
        case failure
    }

    private let lock = NSLock()
    private let reply: Reply
    private var count = 0

    init(_ reply: Reply) {
        self.reply = reply
    }

    var calls: Int {
        lock.withLock { count }
    }

    func previewImageURL(for page: URL) async throws -> URL? {
        lock.withLock { count += 1 }
        switch reply {
        case let .found(url): return url
        case .noDeclaration: return nil
        case .failure: throw URLError(.timedOut)
        }
    }
}

final class PreviewImageResolverTests: XCTestCase {
    private var root: URL!
    private let page = URL(string: "https://www.producthunt.com/products/tower")!
    private let image = URL(string: "https://ph-files.imgix.net/a.png?h=512&w=1024")!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "preview-urls-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testSourcePriorityFileThenCoverThenPage() {
        let file = URL(fileURLWithPath: "/tmp/images/a1b2c3d4.png")
        XCTAssertEqual(
            PreviewSource.forItem(image: file, cover: image.absoluteString, page: page),
            .file(file)
        )
        XCTAssertEqual(PreviewSource.forItem(image: nil, cover: image.absoluteString, page: page), .image(image))
        XCTAssertEqual(PreviewSource.forItem(image: nil, cover: nil, page: page), .page(page))
        XCTAssertNil(PreviewSource.forItem(image: nil, cover: nil, page: nil))
    }

    func testFoundURLIsPersistedAndReusedWithoutNetwork() async {
        let first = StubPageFetcher(.found(image))
        let resolved = await PreviewImageResolver(root: root, fetcher: first).imageURL(forPage: page)
        XCTAssertEqual(resolved, image)

        // 新实例（模拟重启）：读盘记录，不再出网
        let second = StubPageFetcher(.failure)
        let again = await PreviewImageResolver(root: root, fetcher: second).imageURL(forPage: page)
        XCTAssertEqual(again, image)
        XCTAssertEqual(second.calls, 0)
    }

    func testNoDeclarationIsRememberedAsMiss() async {
        let first = StubPageFetcher(.noDeclaration)
        let resolved = await PreviewImageResolver(root: root, fetcher: first).imageURL(forPage: page)
        XCTAssertNil(resolved)

        let second = StubPageFetcher(.found(image))
        let again = await PreviewImageResolver(root: root, fetcher: second).imageURL(forPage: page)
        XCTAssertNil(again, "TTL 内不再读页面")
        XCTAssertEqual(second.calls, 0)
    }

    func testFailureIsRememberedAsMiss() async {
        let resolver = PreviewImageResolver(root: root, fetcher: StubPageFetcher(.failure))
        let first = await resolver.imageURL(forPage: page)
        XCTAssertNil(first)
        let second = StubPageFetcher(.found(image))
        let again = await PreviewImageResolver(root: root, fetcher: second).imageURL(forPage: page)
        XCTAssertNil(again)
        XCTAssertEqual(second.calls, 0)
    }

    func testExpiredMissIsRetried() async throws {
        _ = await PreviewImageResolver(root: root, fetcher: StubPageFetcher(.noDeclaration)).imageURL(forPage: page)
        let record = root.appending(path: PreviewImageResolver.key(for: page))
        let old = Date().addingTimeInterval(-PreviewImageResolver.missTTL - 60)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: record.path)

        let retry = StubPageFetcher(.found(image))
        let resolved = await PreviewImageResolver(root: root, fetcher: retry).imageURL(forPage: page)
        XCTAssertEqual(resolved, image)
        XCTAssertEqual(retry.calls, 1)
    }

    func testConcurrentRequestsForSamePageMerge() async {
        let fetcher = StubPageFetcher(.found(image))
        let resolver = PreviewImageResolver(root: root, fetcher: fetcher)
        let page = page
        async let a = resolver.imageURL(forPage: page)
        async let b = resolver.imageURL(forPage: page)
        async let c = resolver.imageURL(forPage: page)
        let results = await [a, b, c]
        XCTAssertEqual(results, [image, image, image])
        XCTAssertLessThanOrEqual(fetcher.calls, 1)
    }
}
