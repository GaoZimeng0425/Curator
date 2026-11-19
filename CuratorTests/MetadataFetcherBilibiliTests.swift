@testable import Curator
import XCTest

// MARK: - B 站 view API 解码契约（契约 C3 / BR2.1；NFR-S1/S2 验证锚点）

//
// 解码语义用 fixture 驱动纯函数（bilibiliMetadata(fromJSON:)），零真出网；
// 短链解析在文件末尾用 URLProtocol 桩钉两种形态——「终态响应携带最终地址」
// （模拟生产自动跟跳后的单次回调，复审 N-01 修正：桩下系统不自动跟跳）与
// 「手动 3xx 逐跳」（NoAutoRedirectDelegate）。测试契约 custom：写而不跑。

@MainActor final class MetadataFetcherBilibiliTests: XCTestCase {
    /// 内联 fixture：按 C3 响应形状合成 JSON（缺键由参数 nil 控制，NFR-S4；
    /// code 传 nil = 整个 code 字段缺席——对抗评审 2026-11-19 Minor 的风控信封形态）。
    private func fixture(
        code: Int? = 0,
        bvid: String? = "BV1GJ411x7h7",
        title: String? = "【MV】示例标题",
        pic: String? = "https://i0.hdslb.com/bfs/archive/cover.jpg",
        duration: Int? = 630,
        desc: String? = " 一行简介 \n 第二行 ",
        ownerName: String? = "某 UP 主"
    ) throws -> Data {
        let info: [String: Any?] = [
            "bvid": bvid,
            "title": title,
            "pic": pic,
            "duration": duration,
            "desc": desc,
            "owner": ownerName.map { ["name": $0] as [String: Any?] },
        ]
        var envelope: [String: Any?] = ["data": info]
        if let code {
            envelope["code"] = code
        }
        return try JSONSerialization.data(withJSONObject: envelope)
    }

    func testCodeZeroMapsAllFiveFields() throws {
        let metadata = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture()))
        XCTAssertEqual(metadata.title, "【MV】示例标题")
        XCTAssertEqual(metadata.siteName, "bilibili.com", "成功时 site 固定主域（BR2.1）")
        XCTAssertEqual(metadata.description, "一行简介 第二行", "空白折叠与 og:description 同口径（FR2.6；首尾去空、\n+空格折叠为单空格）")
        XCTAssertEqual(metadata.coverURL, "https://i0.hdslb.com/bfs/archive/cover.jpg")
        XCTAssertEqual(metadata.durationSeconds, 630)
        XCTAssertEqual(metadata.ownerName, "某 UP 主")
        XCTAssertEqual(
            metadata.canonicalURL,
            "https://www.bilibili.com/video/BV1GJ411x7h7",
            "canonical 由响应 bvid 构造（BR1.3），非提交 URL"
        )
        XCTAssertNil(metadata.faviconData, "favicon 由分支独立抓取，纯解码产物不含")
        XCTAssertNil(metadata.body, "B 站分支不产正文（NFR7.4 同款解析面纪律）")
    }

    func testDeletedVideoCodeMinus404ThrowsHttpStatus404() throws {
        XCTAssertThrowsError(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(code: -404))) { error in
            XCTAssertEqual(
                error as? MetadataFetchError,
                .httpStatus(404),
                "code=-404=视频已删 → 既有「链接已死」拒收（AC2.1.2）"
            )
        }
    }

    func testOtherNonZeroCodeReturnsNilForGenericFallback() throws {
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(code: 62002)), "稿件不可见等风控码（带残缺 data 也不当成功）")
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(code: -400)), "参数错误码")
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(code: nil)), "缺 code 字段=形状异常 → 失败回落（对抗评审 2026-11-19）")
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(code: 0, bvid: "BV1GJ411x7h7", title: "  ")), "title 空白视为失败（BR2.1）")
    }

    func testMissingKeysToleratedForOptionalsAndRejectedForRequired() throws {
        // 可选键缺席 → nil 容忍，条目照建（NFR-S4/AC2.1.1 残缺可收）
        let sparse = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(
            fromJSON: fixture(pic: nil, duration: nil, desc: nil, ownerName: nil)
        ))
        XCTAssertNil(sparse.coverURL)
        XCTAssertNil(sparse.durationSeconds)
        XCTAssertNil(sparse.description)
        XCTAssertNil(sparse.ownerName)
        XCTAssertEqual(sparse.title, "【MV】示例标题")
        // 非正时长置 nil（entities：durationSeconds >0 不猜）
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(duration: 0))?.durationSeconds)
        // 必需键缺席（bvid/title）/整体非 JSON → 视为失败回落（BR2.1 exception）
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(bvid: nil)))
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(title: nil)))
        XCTAssertNil(try MetadataFetcher.bilibiliMetadata(fromJSON: Data("not json".utf8)))
    }

    func testHTTPCoverUpgradedToHTTPS() throws {
        let metadata = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(
            fromJSON: fixture(pic: "http://i0.hdslb.com/bfs/archive/cover.jpg")
        ))
        XCTAssertEqual(
            metadata.coverURL,
            "https://i0.hdslb.com/bfs/archive/cover.jpg",
            "http 图床一律升 https（ATS 合规，NFR3/AC2.1.5）"
        )
    }

    func testProtocolRelativeOrForeignSchemeCoverBecomesNil() throws {
        let protocolRelative = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(
            fromJSON: fixture(pic: "//i0.hdslb.com/bfs/archive/cover.jpg")
        ))
        XCTAssertNil(protocolRelative.coverURL, "协议相对地址不猜不拼，cover 置 nil（NFR-S2）")
        let dataURL = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(
            fromJSON: fixture(pic: "data:image/png;base64,xxxx")
        ))
        XCTAssertNil(dataURL.coverURL, "非 http(s) scheme 一律拒绝")
    }

    func testOverlongDescriptionTruncatedTo500AfterFolding() throws {
        let long = String(repeating: "字", count: 600)
        let metadata = try XCTUnwrap(try MetadataFetcher.bilibiliMetadata(fromJSON: fixture(desc: long)))
        XCTAssertEqual(metadata.description?.count, 500, "空白折叠后截 500 字符（FR2.6 同口径）")
    }
}

// MARK: - 短链解析两形态（终态响应携带最终地址 / 手动 3xx 逐跳；钉法经复审 N-01 修正）

/// URLProtocol 桩（沿 MetadataFetcherTests 的 StubURLProtocol 模式，零真出网）。
/// 为什么加锁：URLProtocol 回调跑在会话队列而非测试线程，静态桩状态必须自防竞态。
private final class BilibiliStubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var _handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    private nonisolated(unsafe) static var _seen: [String] = []

    static func stub(_ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.withLock { Self._handler = handler }
    }

    static var seenPaths: [String] {
        lock.withLock { Self._seen }
    }

    static func reset() {
        lock.withLock {
            Self._handler = nil
            Self._seen = []
        }
    }

    // URLProtocol 的框架约定是 class func,override 不能改 static——规则误报,精准豁免
    // swiftlint:disable:next static_over_final_class
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    // swiftlint:disable:next static_over_final_class
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self._handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        Self.lock.withLock {
            Self._seen.append(request.url?.path ?? "")
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// 手动跟跳形态注入：实现 willPerformHTTPRedirection 且 completion(nil) =
/// 「不自动跟，把 3xx 响应交回调用方」——模拟 resolveRedirectURL 兜底的会话形态。
private final class NoAutoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

@MainActor final class BilibiliShortLinkResolutionTests: XCTestCase {
    private static let shortLink = URL(string: "https://b23.tv/xyz789")!
    private static let videoPage = URL(string: "https://www.bilibili.com/video/BV1GJ411x7h7")!
    private static let faviconBytes = Data([0x89, 0x50, 0x4E, 0x47])

    override func setUp() {
        super.setUp()
        BilibiliStubURLProtocol.reset()
    }

    private func httpResponse(url: URL, status: Int, body: Data) -> HTTPURLResponse {
        HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": String(body.count)]
        )!
    }

    /// 桩链：view API（code 0）→ favicon 固定；b23 与视频页按形态切换——
    /// - autoFollowTerminal=true：b23 请求直接回「200 终态响应且 response.url=视频页」，
    ///   模拟生产自动跟跳后的单次终态回调（复审 N-01：URLProtocol 桩下系统不自动跟跳，
    ///   真自动跟跳在桩内测不出，只能钉「终态响应携带最终地址」这一关键分支）；
    /// - false：b23 回 302+Location、视频页物理可达——手动 3xx 形态。
    /// 视频正文一律 8KB：钉「封顶消费即止但地址不丢」。
    private func installShortLinkChain(autoFollowTerminal: Bool) throws {
        let apiJSON = try JSONSerialization.data(withJSONObject: [
            "code": 0,
            "data": [
                "bvid": "BV1GJ411x7h7",
                "title": "接口标题",
                "pic": "https://i0.hdslb.com/bfs/archive/cover.jpg",
                "duration": 630,
                "desc": "接口简介",
                "owner": ["name": "某 UP 主"],
            ] as [String: Any?],
        ] as [String: Any?])
        let videoBody = Data(repeating: 0x61, count: 8192)
        BilibiliStubURLProtocol.stub { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            switch (url.host, url.path) {
            case ("b23.tv", "/xyz789"):
                if autoFollowTerminal {
                    // 生产自动跟跳后的回调形态：单条终态响应，最终地址在响应对象上
                    return (httpResponse(url: Self.videoPage, status: 200, body: videoBody), videoBody)
                }
                return (HTTPURLResponse(
                    url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                    headerFields: ["Location": Self.videoPage.absoluteString]
                )!, Data())
            case ("www.bilibili.com", "/video/BV1GJ411x7h7"):
                return (httpResponse(url: url, status: 200, body: videoBody), videoBody)
            case ("api.bilibili.com", "/x/web-interface/view"):
                return (httpResponse(url: url, status: 200, body: apiJSON), apiJSON)
            default:
                return (httpResponse(url: url, status: 200, body: Self.faviconBytes), Self.faviconBytes)
            }
        }
    }

    private func makeFetcher(manualRedirect: Bool = false) -> MetadataFetcher {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [BilibiliStubURLProtocol.self]
        config.urlCache = nil
        if manualRedirect {
            return MetadataFetcher(session: URLSession(
                configuration: config, delegate: NoAutoRedirectDelegate(), delegateQueue: nil
            ))
        }
        return MetadataFetcher(session: URLSession(configuration: config))
    }

    /// 形态一 · 终态响应携带最终地址（生产自动跟跳形态的钉法，复审 N-01 修正）：
    /// 生产无 delegate 会话在单 task 内自动跟完 3xx，回调只出现一次、直接是「200+最终
    /// URL」——URLProtocol 桩下系统不自动跟跳，故以「b23 请求直接回 response.url=视频页
    /// 的终态 200」模拟该回调。关键回归断言：地址取自响应对象——回退成取发起 URL 时
    /// canonical 消失、且会对视频页发出（不该有的）物理请求。
    func testShortLinkTakesFinalURLFromTerminalResponse() async throws {
        try installShortLinkChain(autoFollowTerminal: true)

        let metadata = try await makeFetcher().fetch(Self.shortLink)

        XCTAssertEqual(metadata.canonicalURL, Self.videoPage.absoluteString, "最终地址来自终态响应对象（http.url），不是发起 URL")
        XCTAssertEqual(metadata.title, "接口标题")
        XCTAssertEqual(metadata.durationSeconds, 630)
        XCTAssertEqual(metadata.ownerName, "某 UP 主")
        XCTAssertEqual(
            BilibiliStubURLProtocol.seenPaths,
            ["/xyz789", "/x/web-interface/view", "/favicon.ico"],
            "全程仅 b23 → API → favicon 三条物理 GET：视频页地址来自响应对象，不存在（也不需要）对它的物理请求"
        )
    }

    /// 形态二 · 手动 3xx 逐跳（NoAutoRedirectDelegate 把 3xx 交回调用方的会话形态）：
    /// 沿 Location 物理请求视频页（≤5 跳口径），终态地址同样取自响应对象。
    func testShortLinkFollowsLocationManuallyWhenThreeXXHandedBack() async throws {
        try installShortLinkChain(autoFollowTerminal: false)

        let metadata = try await makeFetcher(manualRedirect: true).fetch(Self.shortLink)

        XCTAssertEqual(metadata.canonicalURL, Self.videoPage.absoluteString, "手动形态沿 Location 跳到最终地址")
        XCTAssertEqual(metadata.title, "接口标题")
        XCTAssertEqual(
            BilibiliStubURLProtocol.seenPaths,
            ["/xyz789", "/video/BV1GJ411x7h7", "/x/web-interface/view", "/favicon.ico"],
            "b23 302 → 手动请求视频页 → API → favicon 四条物理 GET"
        )
    }
}
