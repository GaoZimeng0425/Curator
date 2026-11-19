@testable import Curator
import XCTest

// MARK: - B 站收录编排契约（BR3.1 双段判重 / BR2.2 显式优先；桩 fetcher + 临时目录）

//
// 网络细节归 MetadataFetcherBilibiliTests/MetadataFetcherTests；本文件钉
// 「编排层拿到 canonicalURL 之后怎么判重、怎么落盘」。测试契约 custom：写而不跑。

/// canonical BV 地址（测试夹具常量;文件作用域,默认参数表达式可引用——类内 Self 协变不可用作默认值）。
private let canonicalBVBilibiliFixture = "https://www.bilibili.com/video/BV1GJ411x7h7"

@MainActor final class WikiCaptureServiceBilibiliTests: XCTestCase {
    /// 桩 fetcher（既有 MetadataFetching 协议注入）：按提交 URL 回放固定产物——
    /// 未登记的 URL 回通用形状（canonicalURL=nil），模拟 B 站分支失败/未识别的回落面。
    private final class StubBilibiliFetcher: MetadataFetching {
        var responses: [String: FetchedMetadata] = [:]

        func fetch(_ url: URL) async throws -> FetchedMetadata {
            responses[url.absoluteString]
                ?? FetchedMetadata(title: "通用回退标题", siteName: nil, faviconData: nil)
        }
    }

    private func makeLibrary() -> (WikiLibrary, URL) {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "curator-bili-capture-\(UUID().uuidString)")
        return (WikiLibrary(root: root), root)
    }

    /// B 站形状的抓取产物（五字段补全 + canonical，FR2.1）。
    private func bilibiliMetadata(
        canonicalURL: String? = canonicalBVBilibiliFixture,
        title: String = "接口标题",
        coverURL: String? = "https://i0.hdslb.com/bfs/archive/cover.jpg",
        durationSeconds: Int? = 630,
        ownerName: String? = "某 UP 主",
        description: String? = "接口简介"
    ) -> FetchedMetadata {
        FetchedMetadata(
            title: title,
            siteName: "bilibili.com",
            faviconData: nil,
            description: description,
            canonicalURL: canonicalURL,
            coverURL: coverURL,
            durationSeconds: durationSeconds,
            ownerName: ownerName
        )
    }

    /// AC3.1.1：先经 BV 长链收录（canonical 派生 id），再用 b23 短链收同一视频 → .existing。
    func testCaptureViaBVThenB23ShortLinkDedupsToExisting() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubBilibiliFetcher()
        fetcher.responses["https://www.bilibili.com/video/BV1GJ411x7h7"] = bilibiliMetadata()
        fetcher.responses["https://b23.tv/abc123"] = bilibiliMetadata()
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        guard case let .created(first, degradedMetadata: degraded) = try await service.submit(
            CapturePayload(source: .url, value: "https://www.bilibili.com/video/BV1GJ411x7h7")
        ) else { return XCTFail("首次 BV 收录应建条目") }
        XCTAssertFalse(degraded)
        XCTAssertEqual(first.id, WikiID.derive(from: URLNormalizer.key(canonicalBVBilibiliFixture)))

        let outcome = try await service.submit(CapturePayload(source: .url, value: "https://b23.tv/abc123"))
        guard case let .existing(existing) = outcome else { return XCTFail("同视频 b23 再收录应判重既有") }
        XCTAssertEqual(existing.id, first.id, "同一视频无论 b23 还是 BV/av 长链，派生同一 id（FR3.1）")
    }

    /// AC3.1.2：原始 URL（移动端子域，派生 key 不同）第一段未命中，canonical 派生第二段命中 → .existing。
    func testOriginalKeyMissCanonicalKeyHitReturnsExisting() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let seeded = try library.create(WikiItem(
            id: WikiID.derive(from: URLNormalizer.key(canonicalBVBilibiliFixture)),
            title: "既有条目",
            url: canonicalBVBilibiliFixture,
            type: .videoLink
        ))
        let fetcher = StubBilibiliFetcher()
        fetcher.responses["https://m.bilibili.com/video/BV1GJ411x7h7"] = bilibiliMetadata()
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        let outcome = try await service.submit(
            CapturePayload(source: .url, value: "https://m.bilibili.com/video/BV1GJ411x7h7")
        )
        guard case let .existing(existing) = outcome else { return XCTFail("canonical 二段判重应命中既有") }
        XCTAssertEqual(existing.id, seeded.id)
    }

    /// AC1.1.1/BR3.1 落盘口径：两段皆未命中 → 新建条目 id/url 一律由 canonicalURL 派生，五字段补全。
    func testBothStagesMissDerivesIDAndURLFromCanonical() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubBilibiliFetcher()
        fetcher.responses["https://b23.tv/xyz789"] = bilibiliMetadata()
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        guard case let .created(item, degradedMetadata: degraded) = try await service.submit(
            CapturePayload(source: .url, value: "https://b23.tv/xyz789")
        ) else { return XCTFail("应新建条目") }
        XCTAssertFalse(degraded)
        XCTAssertEqual(item.url, canonicalBVBilibiliFixture, "落盘 url=canonical（AC1.1.1）")
        XCTAssertEqual(item.id, WikiID.derive(from: URLNormalizer.key(canonicalBVBilibiliFixture)), "id 由 canonical 派生（AC1.1.1）")
        XCTAssertEqual(item.title, "接口标题")
        XCTAssertEqual(item.cover, "https://i0.hdslb.com/bfs/archive/cover.jpg")
        XCTAssertEqual(item.duration, 630)
        XCTAssertEqual(item.author, "某 UP 主")
        XCTAssertEqual(item.description, "接口简介")
        XCTAssertEqual(item.site, "bilibili.com")
    }

    /// AC2.1.4/BR2.2：显式传入的 title/cover 不被接口覆盖；author/duration 无显式入口恒为补全。
    func testExplicitTitleAndCoverNotOverridden() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubBilibiliFetcher()
        fetcher.responses["https://b23.tv/explicit"] = bilibiliMetadata(
            title: "接口标题",
            coverURL: "https://i0.hdslb.com/bfs/archive/api-cover.jpg"
        )
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        guard case let .created(item, _) = try await service.submit(CapturePayload(
            source: .url,
            value: "https://b23.tv/explicit",
            title: "扩展带的标题",
            cover: "https://example.com/explicit.png"
        )) else { return XCTFail("应新建条目") }
        XCTAssertEqual(item.title, "扩展带的标题", "显式 title 优先（AC2.1.4）")
        XCTAssertEqual(item.cover, "https://example.com/explicit.png", "显式 cover 优先（AC2.1.4）")
        XCTAssertEqual(item.author, "某 UP 主", "author 无显式入口，恒为补全（BR2.2）")
        XCTAssertEqual(item.duration, 630, "duration 无显式入口，恒为补全（BR2.2）")
    }

    /// AC1.1.2：番剧 ss 不识别——fetcher 回通用形状（无 canonical），按原始 URL 口径落盘。
    func testBangumiGoesGenericPathKeepsOriginalDerivation() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubBilibiliFetcher()
        fetcher.responses["https://www.bilibili.com/bangumi/play/ss424"] = FetchedMetadata(
            title: "番剧页标题", siteName: nil, faviconData: nil, description: nil
        )
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        guard case let .created(item, _) = try await service.submit(
            CapturePayload(source: .url, value: "https://www.bilibili.com/bangumi/play/ss424")
        ) else { return XCTFail("番剧应走通用路径照常收录（AC1.1.2）") }
        XCTAssertEqual(item.url, "https://www.bilibili.com/bangumi/play/ss424", "canonical 缺失 → 完全既有单段行为（BR3.1 exception）")
        XCTAssertEqual(
            item.id,
            WikiID.derive(from: URLNormalizer.key("https://www.bilibili.com/bangumi/play/ss424")),
            "非 B 站路径判重行为与现状完全一致（AC3.1.3）"
        )
        XCTAssertEqual(item.title, "番剧页标题")
        XCTAssertNil(item.author)
        XCTAssertNil(item.duration)
        XCTAssertNil(item.cover)
    }

    /// AC1.1.3：短链解析失败 → 保留原始 b23 URL 按通用路径收录，不报错阻断。
    /// 桩回放的是 MetadataFetcher 短链失败后的回落形态：通用产物、canonicalURL=nil。
    func testShortLinkResolutionFailureKeepsOriginalURL() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = WikiCaptureService(library: library, fetcher: StubBilibiliFetcher())

        guard case let .created(item, degradedMetadata: degraded) = try await service.submit(
            CapturePayload(source: .url, value: "https://b23.tv/deadbeef")
        ) else { return XCTFail("短链失败应回落通用照常收录（AC1.1.3）") }
        XCTAssertFalse(degraded, "通用抓取成功不算降级残缺")
        XCTAssertEqual(item.url, "https://b23.tv/deadbeef", "原始 b23 URL 保留")
        XCTAssertEqual(item.id, WikiID.derive(from: URLNormalizer.key("https://b23.tv/deadbeef")))
        XCTAssertEqual(item.title, "通用回退标题")
        XCTAssertNil(item.author, "回落路径扩展字段 nil（BR2.1 exception）")
        XCTAssertNil(item.duration)
    }
}
