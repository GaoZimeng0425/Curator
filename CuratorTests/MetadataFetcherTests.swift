@testable import Curator
import Foundation
import XCTest

// MARK: - URLProtocol 桩（零真出网的硬保证）

/// 全部请求钉死在桩内：出网边界（两 GET / GET-only / 字节封顶）在这里可观测。
/// 为什么加锁：URLProtocol 回调跑在会话队列而非测试线程，静态桩状态必须自防竞态。
private final class StubURLProtocol: URLProtocol {
    struct SeenRequest: Equatable {
        let method: String?
        let path: String
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var _handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    private nonisolated(unsafe) static var _seen: [SeenRequest] = []

    static func stub(_ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.withLock { Self._handler = handler }
    }

    static var seenRequests: [SeenRequest] {
        lock.withLock { Self._seen }
    }

    static func reset() {
        lock.withLock {
            Self._handler = nil
            Self._seen = []
        }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self._handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        Self.lock.withLock {
            Self._seen.append(SeenRequest(method: request.httpMethod, path: request.url?.path ?? ""))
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

// MARK: - I/O 层（BR2.3 / BR2.5 / NFR7.3 / NFR5）

@MainActor final class MetadataFetcherTests: XCTestCase {
    private static let htmlURL = URL(string: "https://example.com/article")!
    private static let faviconBytes = Data([0x89, 0x50, 0x4E, 0x47])

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    private func makeFetcher() -> MetadataFetcher {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        config.urlCache = nil
        return MetadataFetcher(session: URLSession(configuration: config))
    }

    private func httpResponse(url: URL, status: Int, body: Data) -> HTTPURLResponse {
        HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": String(body.count)]
        )!
    }

    /// 无 favicon 声明时的兜底路径：声明缺失才回退 /favicon.ico。
    private func declaredIconHTML() -> (String, String) {
        let html = """
        <html><head>
        <meta property="og:title" content="声明图标">
        <link rel="icon" href="/icons/custom.png">
        </head><body></body></html>
        """
        return (html, "/icons/custom.png")
    }

    /// BR2.5 恰两个原始 GET：目标 HTML + 一次 favicon（声明路径优先），全部 GET-only。
    func testFetchIssuesExactlyTwoRawGETsResolvingDeclaredFavicon() async throws {
        let (html, iconPath) = declaredIconHTML()
        let htmlBody = Data(html.utf8)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/article":
                (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            case iconPath:
                (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            default:
                throw URLError(.badURL)
            }
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "声明图标")
        XCTAssertEqual(metadata.faviconData, Self.faviconBytes)
        XCTAssertEqual(
            StubURLProtocol.seenRequests.map(\.path),
            ["/article", iconPath],
            "恰好两个原始 GET：HTML + favicon，且 favicon 走声明路径"
        )
        XCTAssertTrue(
            StubURLProtocol.seenRequests.allSatisfy { $0.method == "GET" },
            "收录抓取只允许 GET（NFR7.3）"
        )
    }

    /// 两层超时配置：请求级 2s（空闲快失败）+ 资源级 4s（单 GET 含重定向链硬上界）。
    /// 口径（nfr-design R-01 修正）：单 GET 硬上界 4s，fetch 步骤两 GET 串行最坏 ≈8s。
    func testSessionConfigurationPinsTwoLayerTimeoutBudget() {
        let config = MetadataFetcher.makeSessionConfiguration()
        XCTAssertEqual(config.timeoutIntervalForRequest, 2, "请求级空闲超时 2s")
        XCTAssertEqual(config.timeoutIntervalForResource, 4, "资源级硬上界 4s（滴流响应被系统硬切）")
    }

    /// HTML 字节封顶 8MB：声明超限即失败上抛——这是编排层降级裸链接的入口。
    func testHTMLOverByteCapThrowsInsteadOfBuffering() async throws {
        let oversize = Data(repeating: 0x61, count: 8 * 1024 * 1024 + 1)
        let response = try XCTUnwrap(HTTPURLResponse(
            url: Self.htmlURL, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": String(oversize.count)]
        ))
        StubURLProtocol.stub { _ in (response, Data()) }

        do {
            _ = try await makeFetcher().fetch(Self.htmlURL)
            XCTFail("HTML 超 8MB 必须失败上抛，不得全量进内存")
        } catch let error as MetadataFetchError {
            XCTAssertEqual(error, .bodyTooLarge(byteCap: 8 * 1024 * 1024))
        } catch {
            XCTFail("必须是字节封顶错误，实际 \(error)")
        }
    }

    /// favicon 字节封顶 1MB：独立降级——图标缺失但条目元数据照常返回（NFR5 不阻断）。
    func testFaviconOverByteCapDegradesIndependently() async throws {
        let htmlBody = Data("""
        <html><head><meta property="og:title" content="标题"><title>标题</title></head></html>
        """.utf8)
        let oversizeResponse = try XCTUnwrap(try HTTPURLResponse(
            url: XCTUnwrap(URL(string: "https://example.com/favicon.ico")),
            statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": String(1024 * 1024 + 1)]
        ))
        StubURLProtocol.stub { request in
            if request.url?.path == "/article" {
                return (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            }
            return (oversizeResponse, Data())
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "标题")
        XCTAssertNil(metadata.faviconData, "favicon 超限只丢图标，不拖垮条目")
    }

    /// og:title / og:site_name 提取（BR2.3 成功路径，入 sourceSite）。
    func testExtractsOpenGraphTitleAndSiteName() async throws {
        let htmlBody = Data("""
        <html><head>
        <meta property="og:site_name" content="示例站">
        <meta property="og:title" content="开放图谱标题">
        <title>不该用</title>
        </head></html>
        """.utf8)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            if request.url?.path == "/article" {
                return (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            }
            return (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "开放图谱标题")
        XCTAssertEqual(metadata.siteName, "示例站")
    }

    /// 无 og:title 时 `<title>` 兜底：标题永远有值可用（裸链接降级前的最后一级）。
    func testFallsBackToTitleTagWhenOpenGraphMissing() async throws {
        let htmlBody = Data("""
        <html><head><title>标签页标题</title></head></html>
        """.utf8)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            if request.url?.path == "/article" {
                return (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            }
            return (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "标签页标题")
    }

    /// favicon 网络失败独立降级：图标请求挂掉，元数据照常返回。
    func testFaviconNetworkFailureDoesNotBlockMetadata() async throws {
        let htmlBody = Data("""
        <html><head><meta property="og:title" content="标题"></head></html>
        """.utf8)
        StubURLProtocol.stub { request in
            if request.url?.path == "/article" {
                return (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            }
            throw URLError(.notConnectedToInternet)
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "标题")
        XCTAssertNil(metadata.faviconData)
    }

    /// 重定向跳转链属同一请求（BR2.5 不另计）：302 跟随后仍只有 HTML + favicon 两条 fetcher 发起的链。
    func testRedirectChainCountsAsSingleRawRequest() async throws {
        let finalURL = try XCTUnwrap(URL(string: "https://example.com/article-final"))
        let htmlBody = Data("""
        <html><head><meta property="og:title" content="跳转后的标题"></head></html>
        """.utf8)
        let redirectBody = Data()
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/article":
                let redirect = HTTPURLResponse(
                    url: request.url!, statusCode: 302, httpVersion: "HTTP/1.1",
                    headerFields: ["Location": "/article-final"]
                )!
                return (redirect, redirectBody)
            case "/article-final":
                return (self.httpResponse(url: finalURL, status: 200, body: htmlBody), htmlBody)
            default:
                return (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            }
        }

        let metadata = try await makeFetcher().fetch(Self.htmlURL)

        XCTAssertEqual(metadata.title, "跳转后的标题")
        XCTAssertEqual(
            StubURLProtocol.seenRequests.map(\.path),
            ["/article", "/article-final", "/favicon.ico"],
            "重定向跟随算同一 HTML 请求链，不产生第三条独立抓取"
        )
    }
}
