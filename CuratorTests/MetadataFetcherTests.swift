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

    /// 两层超时配置：请求级 8s + 资源级 15s。
    /// 口径修订（2026-11-04 用户裁决=代码为准）：实战调松 2s/4s → 8s/15s
    /// （慢站/大站 favicon 原口径偏紧；修订条见 u2 security-requirements.md）。
    func testSessionConfigurationPinsTwoLayerTimeoutBudget() {
        let config = MetadataFetcher.makeSessionConfiguration()
        XCTAssertEqual(config.timeoutIntervalForRequest, 8, "请求级空闲超时 8s（实战调松）")
        XCTAssertEqual(config.timeoutIntervalForResource, 15, "资源级硬上界 15s（含重定向链，滴流响应被系统硬切）")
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

    /// Product Hunt 产品页：正文落「## Product Hunt 介绍」区块（库里 PH 条目的存量格式）；
    /// 首页是榜单不是条目，照常抓元数据、不落区块。
    func testProductHuntProductPageCarriesIntroBlockButHomePageDoesNot() async throws {
        let intro = "Linear is a purpose-built tool for planning and building products"
        let htmlBody = Data(#"""
        <html><head>
        <meta property="og:title" content="Linear — Plan and build products">
        <meta property="og:description" content="\#(intro)">
        </head></html>
        """#.utf8)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            let isPage = request.url?.path == "/products/linear" || request.url?.path == "/"
            return (self.httpResponse(url: request.url!, status: 200, body: isPage ? htmlBody : iconBody), isPage ? htmlBody : iconBody)
        }

        let product = try await makeFetcher().fetch(XCTUnwrap(URL(string: "https://www.producthunt.com/products/linear")))
        let home = try await makeFetcher().fetch(XCTUnwrap(URL(string: "https://www.producthunt.com/")))

        XCTAssertEqual(product.title, "Linear — Plan and build products")
        XCTAssertEqual(product.description, intro)
        XCTAssertEqual(product.body, "## Product Hunt 介绍\n\n\(intro)")
        XCTAssertEqual(home.title, "Linear — Plan and build products", "首页照常抓元数据")
        XCTAssertNil(home.body, "首页不是产品条目：不落介绍区块")
    }
}

// MARK: - GitHub API 分支（2026-11-04 需求：名字/描述/README 正文三件带全）

@MainActor final class GitHubRepoFetchTests: XCTestCase {
    private static let repoPageURL = URL(string: "https://github.com/apple/swift-argument-parser")!
    private static let faviconBytes = Data([0x89, 0x50, 0x4E, 0x47])
    private static let readme = "# Swift Argument Parser\n\nUsage: declare a type..."

    /// 正文新格式（库里 GitHub 条目的存量形状）的稳定前缀：`## README` 区块头 + 简介引文 + 仓库名行。
    /// 这份夹具没有星数 / 协议 / 语言，所以仓库名行后面不带「 · …」。
    private static let readmeBlockPrefix = "## README\n\n> GitHub 简介:Straightforward, type-safe argument parsing for Swift\n> apple/swift-argument-parser"

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    /// 断言一份正文是「## README」区块：稳定前缀在前，README 原文在其下。
    /// 不断言整串相等：取数日期等细节变了不该让用例红。
    private func assertReadmeBlock(_ body: String?, file: StaticString = #filePath, line: UInt = #line) {
        guard let body else {
            return XCTFail("正文缺席，应当是「## README」区块", file: file, line: line)
        }
        XCTAssertTrue(body.hasPrefix(Self.readmeBlockPrefix), "区块头 + 简介引文 + 仓库名行在前", file: file, line: line)
        XCTAssertTrue(body.contains(Self.readme), "README 原文在其下", file: file, line: line)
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

    /// GitHub 真实信封形状：base64 每 60 字符插换行，JSONSerialization 负责转义。
    private func readmeEnvelope(markdown: String) throws -> Data {
        let raw = Data(markdown.utf8).base64EncodedString()
        var chunked = ""
        var start = raw.startIndex
        while start < raw.endIndex {
            let end = raw.index(start, offsetBy: 60, limitedBy: raw.endIndex) ?? raw.endIndex
            chunked += raw[start ..< end] + "\n"
            start = end
        }
        return try JSONSerialization.data(withJSONObject: ["encoding": "base64", "content": chunked])
    }

    private func repoJSON(description: String? = "Straightforward, type-safe argument parsing for Swift") -> Data {
        let info: [String: Any?] = ["full_name": "apple/swift-argument-parser", "description": description]
        return try! JSONSerialization.data(withJSONObject: info)
    }

    /// 三 GET 口径：repo JSON + README + favicon，全 GET-only；title/description/body 落位。
    func testGitHubRepoFetchesThreeGETsCarryingNameDescriptionReadme() async throws {
        let repoBody = repoJSON()
        let envelope = try readmeEnvelope(markdown: Self.readme)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/repos/apple/swift-argument-parser":
                (self.httpResponse(url: request.url!, status: 200, body: repoBody), repoBody)
            case "/repos/apple/swift-argument-parser/readme":
                (self.httpResponse(url: request.url!, status: 200, body: envelope), envelope)
            default:
                (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            }
        }

        let metadata = try await makeFetcher().fetch(Self.repoPageURL)

        XCTAssertEqual(metadata.title, "apple/swift-argument-parser")
        XCTAssertEqual(metadata.siteName, "GitHub")
        XCTAssertEqual(metadata.description, "Straightforward, type-safe argument parsing for Swift")
        assertReadmeBlock(metadata.body)
        XCTAssertEqual(metadata.faviconData, Self.faviconBytes)
        XCTAssertEqual(
            StubURLProtocol.seenRequests.map(\.path),
            ["/repos/apple/swift-argument-parser", "/repos/apple/swift-argument-parser/readme", "/favicon.ico"],
            "GitHub 分支恰好三个 GET：repo 元数据 + README + favicon"
        )
        XCTAssertTrue(StubURLProtocol.seenRequests.allSatisfy { $0.method == "GET" }, "GET-only 口径不变")
    }

    /// README 失败独立降级：title/description 照常，body 缺席不算整条失败。
    func testGitHubReadmeFailureDegradesIndependently() async throws {
        let repoBody = repoJSON()
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/repos/apple/swift-argument-parser":
                (self.httpResponse(url: request.url!, status: 200, body: repoBody), repoBody)
            case "/repos/apple/swift-argument-parser/readme":
                (self.httpResponse(url: request.url!, status: 404, body: Data()), Data())
            default:
                (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            }
        }

        let metadata = try await makeFetcher().fetch(Self.repoPageURL)

        XCTAssertEqual(metadata.title, "apple/swift-argument-parser")
        XCTAssertEqual(metadata.description, "Straightforward, type-safe argument parsing for Swift")
        // README 失败：正文只剩区块头（引文两行），不带 README 原文；名字 / 描述照常
        XCTAssertEqual(metadata.body, Self.readmeBlockPrefix, "README 失败只缺席 README 原文，不拖垮名字/描述")
    }

    /// API 不可用（404/限流）→ 回落通用 HTML 路径：og:title/og:description 照旧。
    func testGitHubAPIFailureFallsBackToGenericHTMLPath() async throws {
        let html = """
        <html><head>
        <meta property="og:title" content="og 兜底标题">
        <meta property="og:description" content="og 兜底描述">
        </head><body></body></html>
        """
        let htmlBody = Data(html.utf8)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/repos/apple/swift-argument-parser":
                (self.httpResponse(url: request.url!, status: 403, body: Data()), Data())
            case "/apple/swift-argument-parser":
                (self.httpResponse(url: request.url!, status: 200, body: htmlBody), htmlBody)
            default:
                (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            }
        }

        let metadata = try await makeFetcher().fetch(Self.repoPageURL)

        XCTAssertEqual(metadata.title, "og 兜底标题")
        XCTAssertEqual(metadata.description, "og 兜底描述")
        XCTAssertNil(metadata.body, "通用路径不产正文（NFR7.4 head 区解析面）")
        XCTAssertEqual(
            StubURLProtocol.seenRequests.map(\.path),
            ["/repos/apple/swift-argument-parser", "/apple/swift-argument-parser", "/favicon.ico"],
            "API 尝试失败后回落页面 GET + favicon"
        )
    }

    /// 识别口径：深路径归一 / .git 剥除 / www 容忍；导航前缀、单段、非 github 主机不认。
    func testRepoDetectionCaliber() {
        func ref(_ url: String) -> GitHubRepoDetection.RepoRef? {
            URL(string: url).flatMap(GitHubRepoDetection.repoRef(from:))
        }
        XCTAssertEqual(ref("https://github.com/apple/swift-argument-parser"), .init(owner: "apple", repo: "swift-argument-parser"))
        XCTAssertEqual(
            ref("https://github.com/apple/swift-argument-parser/blob/main/README.md"),
            ref("https://github.com/apple/swift-argument-parser"),
            "深路径归一到仓库根"
        )
        XCTAssertEqual(ref("https://www.github.com/Apple/Repo.git"), .init(owner: "apple", repo: "Repo"))
        XCTAssertNil(ref("https://github.com/features/actions"), "导航前缀不算仓库")
        XCTAssertNil(ref("https://github.com/apple"), "单段是个人页不是仓库")
        XCTAssertNil(ref("https://gist.github.com/apple/abc"), "gist 主机不走 API 分支")
        XCTAssertNil(ref("https://gitlab.com/apple/repo"), "非 github 主机")
    }

    /// README 信封解码的坏形状拒绝：非 base64 编码 / 坏 base64 → nil。
    func testReadmeMarkdownRejectsMalformedEnvelope() {
        XCTAssertNil(MetadataFetcher.readmeMarkdown(from: Data(#"{"encoding":"utf-8","content":"x"}"#.utf8)))
        XCTAssertNil(MetadataFetcher.readmeMarkdown(from: Data(#"{"encoding":"base64","content":"!!!不合法!!!"}"#.utf8)))
        XCTAssertNil(MetadataFetcher.readmeMarkdown(from: Data("not json".utf8)))
    }

    /// 编排落库：GitHub URL 收录 → description/body 被 API 分支带全，非降级。
    func testCaptureServiceStoresReadmeBodyAndDescription() async throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "curator-gh-capture-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let repoBody = repoJSON()
        let envelope = try readmeEnvelope(markdown: Self.readme)
        let iconBody = Self.faviconBytes
        StubURLProtocol.stub { request in
            switch request.url?.path {
            case "/repos/apple/swift-argument-parser":
                (self.httpResponse(url: request.url!, status: 200, body: repoBody), repoBody)
            case "/repos/apple/swift-argument-parser/readme":
                (self.httpResponse(url: request.url!, status: 200, body: envelope), envelope)
            default:
                (self.httpResponse(url: request.url!, status: 200, body: iconBody), iconBody)
            }
        }
        let library = WikiLibrary(root: root)
        let service = WikiCaptureService(library: library, fetcher: makeFetcher())

        let outcome = try await service.submit(CapturePayload(source: .url, value: "https://github.com/apple/swift-argument-parser"))

        guard case let .created(item, degradedMetadata: degraded) = outcome else {
            return XCTFail("应收录为新条目")
        }
        XCTAssertFalse(degraded)
        XCTAssertEqual(item.title, "apple/swift-argument-parser")
        XCTAssertEqual(item.description, "Straightforward, type-safe argument parsing for Swift")
        assertReadmeBlock(item.body)
        XCTAssertEqual(item.site, "GitHub")
    }

    /// 404 拒收（2026-11-04 用户裁决）：链接已死时报错，不落「域名壳」条目。
    func testNotFoundPageAbortsCaptureWithoutCreatingItem() async throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "curator-404-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        StubURLProtocol.stub { request in
            (self.httpResponse(url: request.url!, status: 404, body: Data()), Data())
        }
        let library = WikiLibrary(root: root)
        let service = WikiCaptureService(library: library, fetcher: makeFetcher())

        do {
            _ = try await service.submit(CapturePayload(source: .url, value: "https://example.com/gone"))
            XCTFail("404 应报错拒收，而不是降级建条目")
        } catch {
            XCTAssertEqual(error as? CaptureError, .pageNotFound)
            XCTAssertEqual((error as? LocalizedError)?.errorDescription, "页面不存在（404/410），链接已死——未收录")
        }
        let inbox = root.appending(path: "_inbox")
        let written = (try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)) ?? []
        XCTAssertTrue(written.isEmpty, "库里不落任何文件")
    }
}

// MARK: - GitHub / Product Hunt 正文格式（纯函数：与库里存量条目一致的正文形状）

/// 下面三个常量放文件作用域：Repo 的属性默认值在非隔离上下文里求值，引用不到主线程隔离的 Self.xxx。
private let githubIntro = "Straightforward, type-safe argument parsing for Swift"
private let githubReadme = "# Swift Argument Parser\n\nUsage: declare a type..."
/// 取数日期夹具：2026-01-01 正午（UTC）——任何时区读出来都是同一天，断言不受机器时区影响。
private let githubFetchedOn = ISO8601DateFormatter().date(from: "2026-01-01T12:00:00Z")!

@MainActor final class MetadataFetcherBodyFormatTests: XCTestCase {
    /// 区块头 + 简介引文（取数时这三行固定，后面接仓库名行）
    private static let readmeHeader = "## README\n\n> GitHub 简介:\(githubIntro)\n"

    /// githubBody 的一份入参；默认字段带全
    private struct Repo {
        var description: String? = githubIntro
        var stars: Int? = 512
        var license: String? = "MIT"
        var language: String? = "Swift"
        var readme: String? = githubReadme
    }

    // MARK: GitHub

    /// 字段带全：区块头 → 空行 → 简介引文 → 仓库名行（★ 星数(取数日期) · 协议 · 语言）→ 空行 → README 原文
    func testGithubBodyCarriesEveryField() {
        XCTAssertEqual(
            body(),
            Self.readmeHeader + "> apple/swift-argument-parser · ★ 512(2026-01-01) · MIT · Swift\n\n"
                + "# Swift Argument Parser\n\nUsage: declare a type..."
        )
    }

    /// 缺星数 / 协议 / 语言：仓库名行只列有的那几样，前后不留空的「 · 」；空白的协议 / 语言不算有值
    func testGithubBodyOmitsMissingStarsLicenseAndLanguage() {
        XCTAssertEqual(
            body(Repo(stars: nil, license: nil, language: nil, readme: nil)),
            Self.readmeHeader + "> apple/swift-argument-parser",
            "三样都缺：仓库名行后面什么都不加"
        )
        XCTAssertEqual(
            body(Repo(license: nil, language: nil, readme: nil)),
            Self.readmeHeader + "> apple/swift-argument-parser · ★ 512(2026-01-01)",
            "只剩星数：只列星数"
        )
        XCTAssertEqual(
            body(Repo(stars: nil, readme: nil)),
            Self.readmeHeader + "> apple/swift-argument-parser · MIT · Swift",
            "缺星数：协议与语言照列"
        )
        XCTAssertEqual(
            body(Repo(license: "  ", language: "", readme: nil)),
            Self.readmeHeader + "> apple/swift-argument-parser · ★ 512(2026-01-01)",
            "空白的协议 / 语言当没有"
        )
    }

    /// 没有 README：只有区块头，后面不拖空行
    func testGithubBodyWithoutReadmeIsJustTheHeader() {
        XCTAssertEqual(
            body(Repo(readme: nil)),
            Self.readmeHeader + "> apple/swift-argument-parser · ★ 512(2026-01-01) · MIT · Swift"
        )
    }

    /// 没有描述：简介写「（无）」；空串、空白同样算没有
    func testGithubBodyWritesPlaceholderWhenDescriptionIsMissing() {
        let expected = "## README\n\n> GitHub 简介:（无）\n> apple/swift-argument-parser · ★ 512(2026-01-01) · MIT · Swift\n\n"
            + "# Swift Argument Parser\n\nUsage: declare a type..."
        XCTAssertEqual(body(Repo(description: nil)), expected)
        XCTAssertEqual(body(Repo(description: "")), expected, "空串算没有")
        XCTAssertEqual(body(Repo(description: "   ")), expected, "空白算没有")
    }

    /// 取数日期写成 yyyy-MM-dd；星数走系统数字格式（千分位随系统语言，不写死）
    func testGithubBodyFormatsFetchedDateAndStars() {
        XCTAssertTrue(body().contains("★ 512(2026-01-01)"), "「★ 星数(取数日期)」，日期是 yyyy-MM-dd")
        XCTAssertTrue(body(Repo(stars: 12345)).contains("★ 12345(2026-01-01)"), "星数写纯数字：与库里存量一致，也不随系统语言变")
    }

    // MARK: Product Hunt

    /// 产品页 = /products/… 与 /posts/…（路径不分大小写、带不带 www 都认）；首页、其它路径、别的站不算
    func testProductHuntPageDetection() {
        XCTAssertTrue(isProductHuntPage("https://www.producthunt.com/products/linear"))
        XCTAssertTrue(isProductHuntPage("https://www.producthunt.com/products/linear/reviews"))
        XCTAssertTrue(isProductHuntPage("https://www.producthunt.com/posts/notion-launch"))
        XCTAssertTrue(isProductHuntPage("https://producthunt.com/products/linear"), "不带 www 也认")
        XCTAssertTrue(isProductHuntPage("https://www.producthunt.com/PRODUCTS/Linear"), "路径不分大小写")
        XCTAssertFalse(isProductHuntPage("https://www.producthunt.com/"), "首页是榜单，不是条目")
        XCTAssertFalse(isProductHuntPage("https://www.producthunt.com/launches"))
        XCTAssertFalse(isProductHuntPage("https://example.com/products/x"), "别的站的同名路径不算")
        XCTAssertFalse(isProductHuntPage("https://producthunt.com.evil.example/products/x"), "域名后缀碰瓷不算")
        XCTAssertFalse(isProductHuntPage("/products/linear"), "没有 host 的相对地址不算")
    }

    /// 有描述出「## Product Hunt 介绍」区块；没有描述不出（不落一个空区块）
    func testProductHuntBodyIsIntroBlockOrNil() {
        let expected = "## Product Hunt 介绍\n\nLinear is a better way to build products"
        XCTAssertEqual(MetadataFetcher.productHuntBody(description: "Linear is a better way to build products"), expected)
        XCTAssertNil(MetadataFetcher.productHuntBody(description: nil))
        XCTAssertNil(MetadataFetcher.productHuntBody(description: ""), "空串不出区块")
        XCTAssertNil(MetadataFetcher.productHuntBody(description: "  "), "空白不出区块")
    }

    // MARK: 辅助

    private func body(_ repo: Repo = Repo()) -> String {
        MetadataFetcher.githubBody(
            fullName: "apple/swift-argument-parser",
            description: repo.description,
            stars: repo.stars,
            license: repo.license,
            language: repo.language,
            readme: repo.readme,
            fetchedOn: githubFetchedOn
        )
    }

    private func isProductHuntPage(_ raw: String) -> Bool {
        URL(string: raw).map(MetadataFetcher.isProductHuntPage) ?? false
    }
}
