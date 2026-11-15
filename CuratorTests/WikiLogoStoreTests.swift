@testable import Curator
import XCTest

// MARK: - LogoStore 契约：魔数嗅探、主机名安全化、缓存闭环、单主机单次出网

//
// 只操作临时目录 + 注入抓取桩，零网络副作用。

final class WikiLogoStoreTests: XCTestCase {
    private var cacheRoot: URL!

    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + [UInt8](repeating: 0, count: 88))
    private let ico = Data([0x00, 0x00, 0x01, 0x00] + [UInt8](repeating: 0, count: 92))
    private let html = Data("<html><body>404 page padding padding padding padding</body></html>".utf8)

    override func setUpWithError() throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "curator-logos-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cacheRoot = dir
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: cacheRoot)
    }

    func testSniffImageExtensionAcceptsWhitelistAndRejectsRest() {
        XCTAssertEqual(LogoStore.sniffImageExtension(png), "png")
        XCTAssertEqual(LogoStore.sniffImageExtension(ico), "ico")
        XCTAssertEqual(LogoStore.sniffImageExtension(Data([0x47, 0x49, 0x46, 0x38, 0x39, 0x61] + [0])), "gif")
        XCTAssertEqual(LogoStore.sniffImageExtension(Data([0xFF, 0xD8, 0xFF, 0xE0] + [0])), "jpg")
        XCTAssertEqual(LogoStore.sniffImageExtension(Data("RIFF\0\0\0\0WEBP".utf8)), "webp")
        XCTAssertNil(LogoStore.sniffImageExtension(html))
        XCTAssertNil(LogoStore.sniffImageExtension(Data([0x00])))
        XCTAssertNil(LogoStore.sniffImageExtension(Data()))
    }

    func testSanitizedHostLowercasesAndReplacesIllegalChars() {
        XCTAssertEqual(LogoStore.sanitizedHost("GitHub.COM"), "github.com")
        XCTAssertEqual(LogoStore.sanitizedHost("a_b!c?.com"), "a_b_c_.com")
        XCTAssertEqual(LogoStore.sanitizedHost(""), "unknown")
    }

    func testStoreThenCachedLogoURLRoundTrips() {
        let store = LogoStore(root: cacheRoot, dataFetcher: { _ in throw FetchSentinel() })
        XCTAssertNil(store.cachedLogoURL(host: "example.com"))

        let stored = store.store(host: "Example.COM", data: png)
        XCTAssertNotNil(stored)
        let cached = store.cachedLogoURL(host: "example.com")
        XCTAssertEqual(cached?.lastPathComponent, "example.com.png")
        XCTAssertEqual(cached?.path, stored?.path)

        // 伪装成图片的 HTML 落不到盘
        XCTAssertNil(store.store(host: "evil.com", data: html))
        XCTAssertNil(store.cachedLogoURL(host: "evil.com"))
    }

    func testStoreReplacesStaleExtensionVariant() {
        let store = LogoStore(root: cacheRoot, dataFetcher: { _ in throw FetchSentinel() })
        _ = store.store(host: "example.com", data: ico)
        XCTAssertEqual(store.cachedLogoURL(host: "example.com")?.pathExtension, "ico")
        _ = store.store(host: "example.com", data: png)
        XCTAssertEqual(store.cachedLogoURL(host: "example.com")?.pathExtension, "png")
        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheRoot.appending(path: "example.com.ico").path))
    }

    func testEnsureFetchesOnlyOncePerHostAndCaches() async {
        let counter = FetchCounter()
        let store = LogoStore(root: cacheRoot) { url in
            await counter.increment()
            XCTAssertTrue(url.host?.hasSuffix("example.com") == true)
            return self.png
        }
        let first = await store.ensure(host: "example.com")
        let second = await store.ensure(host: "example.com")
        let third = await store.ensure(host: "example.com")
        XCTAssertEqual(first, second)
        XCTAssertEqual(second, third)
        let count = await counter.count
        XCTAssertEqual(count, 1, "同一 host 惰性补抓只应出网一次")
    }

    func testEnsureGivesUpOnNonImageResponseWithoutCaching() async {
        let counter = FetchCounter()
        let store = LogoStore(root: cacheRoot) { _ in
            await counter.increment()
            return self.html
        }
        let result = await store.ensure(host: "example.com")
        XCTAssertNil(result)
        XCTAssertNil(store.cachedLogoURL(host: "example.com"))
        let count = await counter.count
        XCTAssertEqual(count, 1)
    }

    func testTinyCorruptCacheIsIgnoredAndRefetched() async throws {
        // 残片缓存（收录期写坏的 4B 文本壳）不算数：读路径忽略，补抓覆盖
        try Data("junk".utf8).write(to: cacheRoot.appending(path: "example.com.png"))
        let store = LogoStore(root: cacheRoot) { _ in self.png }
        XCTAssertNil(store.cachedLogoURL(host: "example.com"), "残片不应被当成有效缓存")

        let fetched = await store.ensure(host: "example.com")
        XCTAssertNotNil(fetched)
        XCTAssertEqual(store.cachedLogoURL(host: "example.com")?.pathExtension, "png")
        XCTAssertNil(store.store(host: "tiny.com", data: Data([0x89, 0x50, 0x4E, 0x47])), "小于门槛的图不落盘")
    }
}

private struct FetchSentinel: Error {}

private actor FetchCounter {
    private(set) var count = 0
    func increment() {
        count += 1
    }
}
