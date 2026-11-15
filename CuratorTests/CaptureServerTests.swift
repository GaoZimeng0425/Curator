@testable import Curator
import XCTest

// MARK: - C2 注入替身（文件树真落盘，行为可脚本化）

/// mock C2 submitter：底下是真文件树（判重/落盘语义不重写），
/// 只脚本化「成功/抛错/挂起」三种编排行为——服务端只做转接（BR3.7），
/// 测试也只注入编排行为，不做行为 mock。
@MainActor final class ScriptedSubmitter: WikiCaptureSubmitting {
    enum Behavior {
        case passthrough
        case fail
        case hang(seconds: Double)
    }

    private let library: WikiLibrary
    var behavior: Behavior = .passthrough
    private(set) var submitCount = 0

    init(root: URL) {
        library = WikiLibrary(root: root)
    }

    func submit(_ payload: CapturePayload) async throws -> WikiCaptureOutcome {
        submitCount += 1
        switch behavior {
        case .fail:
            throw CaptureError.internalFailure("注入的服务端故障")
        case let .hang(seconds):
            // 5s 预算的慢编排注入：真睡满（不含取消响应）——预算竞速是服务端的责任
            try await Task.sleep(for: .seconds(seconds))
        case .passthrough:
            break
        }
        let capture = WikiCaptureService(library: library, fetcher: StubMetadataFetcher())
        return try await capture.submit(payload)
    }

    /// 条目终态观察（5s 两可断言：要么不存在要么完整）。
    var entries: [WikiItem] {
        library.items
    }
}

/// 元数据抓取桩：固定可解析产物；断言要点是「真实落盘链路」，抓取细节归 MetadataFetcherTests。
private struct StubMetadataFetcher: MetadataFetching {
    func fetch(_ url: URL) async throws -> FetchedMetadata {
        FetchedMetadata(
            title: "示例条目 " + (url.host ?? ""),
            siteName: url.host,
            faviconData: nil,
            description: "示例描述"
        )
    }
}

// MARK: - ServerFixtures（回环请求合成，T7①）

enum ServerFixtures {
    static let boundary = "curator-u3-server-boundary"

    /// 真占一个回环临时端口（用后即释）：让注入的端口「确实已占用」，
    /// 服务端每次重绑都撞失败——不必耗尽成千上万个系统端口，
    /// 一个被占端口 × 重试上限就足以逼出 degraded（T7④ 注入机制）。
    /// 为什么不用特权端口：现代 macOS 无 root 也允许绑低端口，已不可靠。
    /// 为什么直接复用引擎：生产同一条绑定路径在本进程已验证可用，
    /// 自写监听在沙盒细节上与引擎存在不可见差异（同参数 EINVAL）。
    static func holdLoopbackPort() -> (port: UInt16, release: () -> Void)? {
        let holderEngine = CaptureServerEngine()
        guard let port = holderEngine.bind(port: 0) else {
            holderEngine.shutdown()
            return nil
        }
        return (port, { holderEngine.shutdown() })
    }

    static func multipartBody(payloadJSON: String, imageBytes: Data?) -> Data {
        var data = Data()
        data.append(Data("--\(boundary)\r\n".utf8))
        data.append(Data("Content-Disposition: form-data; name=\"payload\"\r\n".utf8))
        data.append(Data("Content-Type: application/json\r\n\r\n".utf8))
        data.append(Data(payloadJSON.utf8))
        data.append(Data("\r\n".utf8))
        if let imageBytes {
            data.append(Data("--\(boundary)\r\n".utf8))
            data.append(Data("Content-Disposition: form-data; name=\"image\"; filename=\"shot.png\"\r\n".utf8))
            data.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
            data.append(imageBytes)
            data.append(Data("\r\n".utf8))
        }
        data.append(Data("--\(boundary)--\r\n".utf8))
        return data
    }

    static func captureRequest(
        baseURL: URL, token: String?, payloadJSON: String, imageBytes: Data? = nil
    ) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "capture"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        request.httpBody = multipartBody(payloadJSON: payloadJSON, imageBytes: imageBytes)
        return request
    }
}

// MARK: - CaptureServer 回环全景（W3/W4 / BR3.4-3.7 / T7①④）

@MainActor final class CaptureServerTests: XCTestCase {
    private var baseDir: URL!
    private var directoryStore: ChannelDirectoryStore!
    private var pairStore: PairTokenStore!
    private var submitter: ScriptedSubmitter!
    private var server: CaptureServer!
    private var directory: ChannelDirectory!
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-u3-server-\(UUID().uuidString)")
        directoryStore = ChannelDirectoryStore(baseURL: baseDir)
        pairStore = PairTokenStore(baseURL: baseDir)
        submitter = ScriptedSubmitter(root: baseDir.appending(path: "wiki"))
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, pairTokenStore: pairStore
        )
        // 回环请求全走真 URLSession：测的就是 C4 wire 面，不做 URLProtocol mock
        session = URLSession(configuration: .ephemeral)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: baseDir)
        super.tearDown()
    }

    /// 每个用例先真实起停一轮（真实 NWListener + 随机端口 + 真目录写盘）。
    private func startRunningServer() throws {
        let result = server.start()
        guard case let .running(dir) = result else {
            return XCTFail("正常路径必须 running，实际 \(result)")
        }
        directory = dir
    }

    private var baseURL: URL {
        URL(string: "http://127.0.0.1:\(directory!.port)")!
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        return try (data, XCTUnwrap(response as? HTTPURLResponse))
    }

    /// 5s 两可断言（nfr-design R-01/R-05）：必得 500 之外，
    /// 条目终态要么不存在要么完整——无半写由 C1 upsert 原子性承载，不按取消时机断言。
    private func assertNoPartialItem(_ file: StaticString = #filePath, line: UInt = #line) {
        for item in submitter.entries {
            XCTAssertFalse(
                item.canonicalKey.isEmpty || item.title.isEmpty,
                "条目 \(item.canonicalKey) 必须是完整终态（无半写）",
                file: file, line: line
            )
        }
    }

    /// 200 两态（BR3.7）：created → existing——判重语义由真容器承载，服务端只转接。
    func testCaptureRoundTripReturnsCreatedThenExisting() async throws {
        try startRunningServer()
        let request = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: directory.token,
            payloadJSON: #"{"source":"url","value":"https://example.com/loopback"}"#
        )

        let (firstBody, firstResponse) = try await send(request)
        XCTAssertEqual(firstResponse.statusCode, 200)
        XCTAssertTrue(
            String(decoding: firstBody, as: UTF8.self).contains(#""outcome":"created""#),
            "首次收录回 created：\(String(decoding: firstBody, as: UTF8.self))"
        )

        let (secondBody, secondResponse) = try await send(request)
        XCTAssertEqual(secondResponse.statusCode, 200)
        XCTAssertTrue(
            String(decoding: secondBody, as: UTF8.self).contains(#""outcome":"existing""#),
            "同 URL 重发回 existing（FR2.5）"
        )
        XCTAssertEqual(submitter.submitCount, 2, "每次请求恰一次 C2 转接（BR3.7）")
    }

    /// BR3.5：401 缺失与错误 token 响应字节级一致（状态码+正文+Content-Length）。
    func testUnauthorizedResponsesAreByteIdentical() async throws {
        try startRunningServer()

        let missing = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: nil,
            payloadJSON: #"{"source":"url","value":"https://example.com/no-token"}"#
        )
        let wrong = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
            payloadJSON: #"{"source":"url","value":"https://example.com/wrong-token"}"#
        )

        let (missingBody, missingResponse) = try await send(missing)
        let (wrongBody, wrongResponse) = try await send(wrong)

        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(wrongResponse.statusCode, 401)
        XCTAssertEqual(missingBody, wrongBody, "401 正文必须字节级一致（防探测）")
        XCTAssertEqual(
            missingResponse.value(forHTTPHeaderField: "Content-Length"),
            wrongResponse.value(forHTTPHeaderField: "Content-Length"),
            "Content-Length 一致"
        )
        XCTAssertFalse(missingBody.isEmpty)
        XCTAssertEqual(submitter.submitCount, 0, "401 不触达业务编排")
    }

    /// BR3.6：payload 坏 JSON 经状态机 → 400。
    func testMalformedPayloadJSONResponds400() async throws {
        try startRunningServer()
        let request = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: directory.token,
            payloadJSON: "not-json{{"
        )

        let (_, response) = try await send(request)

        XCTAssertEqual(response.statusCode, 400)
        XCTAssertEqual(submitter.submitCount, 0, "400 不进 C2")
    }

    /// BR3.6/R-03：image 超 10MB → 413，且客户端先收完 413 响应、连接才关闭
    /// （若服务端先断连，客户端拿到的是传输错误而非完整 413）。
    func testOversizedImageResponds413BeforeConnectionClose() async throws {
        try startRunningServer()
        let oversized = Data(repeating: 0xCD, count: MultipartParser.imageByteLimit + 1)
        let request = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: directory.token,
            payloadJSON: #"{"source":"imageData","value":"超大图"}"#,
            imageBytes: oversized
        )

        let (body, response) = try await send(request)

        XCTAssertEqual(response.statusCode, 413)
        XCTAssertEqual(Int(response.value(forHTTPHeaderField: "Content-Length") ?? ""), body.count,
                       "响应体完整送达（先 413 再断连的定序证据）")
        XCTAssertEqual(submitter.submitCount, 0, "超限不落盘不进编排")
    }

    /// W4 错误矩阵：C2 submit 抛错 → 500 留痕不吞错；服务不退（单请求失败，W3）。
    func testSubmitterFailureResponds500AndServerStaysUp() async throws {
        try startRunningServer()
        submitter.behavior = .fail
        let failing = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: directory.token,
            payloadJSON: #"{"source":"url","value":"https://example.com/boom"}"#
        )
        let (_, failureResponse) = try await send(failing)
        XCTAssertEqual(failureResponse.statusCode, 500)

        // running --请求处理异常--> running：下一请求照常服务
        submitter.behavior = .passthrough
        var health = URLRequest(url: baseURL.appending(path: "health"))
        health.setValue(directory.token, forHTTPHeaderField: "X-Curator-Token")
        let (_, healthResponse) = try await send(health)
        XCTAssertEqual(healthResponse.statusCode, 200, "500 不退服务（W3）")
    }

    /// BR3.6 5s 硬预算（两可语义）：注入 20s 慢编排 → 客户端必得 500；
    /// 条目终态要么不存在要么完整——不按取消时机断言（nfr-design 取代声明）。
    func testSlowSubmitterHitsFiveSecondBudget() async throws {
        try startRunningServer()
        submitter.behavior = .hang(seconds: 20)
        let request = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: directory.token,
            payloadJSON: #"{"source":"url","value":"https://example.com/slow"}"#
        )

        let started = Date()
        let (_, response) = try await send(request)
        let elapsed = Date().timeIntervalSince(started)

        XCTAssertEqual(response.statusCode, 500, "预算超期必得 500")
        XCTAssertLessThan(elapsed, 15, "5s 预算必须生效（20s 无预算才会拖满）")
        assertNoPartialItem()
    }

    /// BR3.4/NFR5.2：端口分配器接缝返回已占用端口 × 重试上限 → degraded、
    /// 目录不写；进程内 C2 直调照常（通道关闭不影响收录）。
    func testDegradedWhenPortBindingRetriesExhausted() async throws {
        let holder = try XCTUnwrap(
            ServerFixtures.holdLoopbackPort(),
            "占位监听必须可建立（否则 fixture 失真）"
        )
        defer { holder.release() }
        var providerCalls = 0
        let blockedServer = CaptureServer(
            submitter: submitter,
            directoryStore: directoryStore,
            portProvider: {
                providerCalls += 1
                return holder.port
            }
        )
        defer { blockedServer.stop() }

        let result = blockedServer.start()

        guard case .degraded = result else {
            return XCTFail("重试耗尽必须 degraded，实际 \(result)")
        }
        XCTAssertEqual(providerCalls, CaptureServer.portRetryLimit, "重试恰到上限")
        XCTAssertNil(directoryStore.read(), "degraded 不写目录（BR3.4）")

        // NFR5.2：通道关闭，进程内直调 C2 不受影响
        let outcome = try await submitter.submit(
            CapturePayload(source: .name, value: "进程内直调条目")
        )
        guard case .created = outcome else {
            return XCTFail("进程内收录必须照常成功")
        }
    }

    /// C4：/health 同样鉴权——无 token 401、有 token 200 ok。
    func testHealthEndpointRequiresToken() async throws {
        try startRunningServer()

        var anonymous = URLRequest(url: baseURL.appending(path: "health"))
        let (_, anonymousResponse) = try await send(anonymous)
        XCTAssertEqual(anonymousResponse.statusCode, 401)

        var authorized = URLRequest(url: baseURL.appending(path: "health"))
        authorized.setValue(directory.token, forHTTPHeaderField: "X-Curator-Token")
        let (body, authorizedResponse) = try await send(authorized)
        XCTAssertEqual(authorizedResponse.statusCode, 200)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), "ok")
    }

    /// BR3.4 生命周期：start 写目录（与 running 结果一致）→ stop 删除；
    /// 重启 token 轮换（stale token 不得复用）。
    func testStartWritesDirectoryStopDeletesAndTokenRotates() {
        let first = server.start()
        guard case let .running(firstDirectory) = first else {
            return XCTFail("首次启动必须 running")
        }
        XCTAssertEqual(directoryStore.read(), firstDirectory, "start → 目录联动")

        server.stop()
        XCTAssertNil(directoryStore.read(), "stop → 删除目录")

        let second = server.start()
        guard case let .running(secondDirectory) = second else {
            return XCTFail("重启必须 running")
        }
        XCTAssertNotEqual(
            secondDirectory.token, firstDirectory.token,
            "每次 start 重新生成 token（BR3.4 轮换）"
        )
    }

    /// NFR7.7：正常路径端口为回环随机（系统分配的临时端口，非固定口）。
    func testBoundPortIsLoopbackEphemeral() {
        let result = server.start()
        guard case let .running(directory) = result else {
            return XCTFail("正常启动必须 running")
        }
        XCTAssertGreaterThan(directory.port, 1024, "系统分配的随机临时端口")
        XCTAssertNotEqual(directory.port, 80)
        XCTAssertEqual(directory.pid, Int(ProcessInfo.processInfo.processIdentifier))
    }

    // MARK: u7 扩展配对（pairToken 双凭据，NFR7.11）

    /// 健康检查请求的小工厂：pairToken 用例反复用到同一形态。
    private func healthRequest(token: String?) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "health"))
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        return request
    }

    /// W1/C4 增补：pairToken 与主 token 同权——GET /health 与 POST /capture 双端点放行。
    func testPairTokenAuthorizesHealthAndCapture() async throws {
        try startRunningServer()
        let pairToken = try XCTUnwrap(pairStore.read(), "start 后 pair.json 必须已有配对码")
        XCTAssertEqual(pairToken.count, 64, "SecRandom 32 字节的 hex 形态")

        let (_, healthResponse) = try await send(healthRequest(token: pairToken))
        XCTAssertEqual(healthResponse.statusCode, 200, "pairToken 过 /health（W1 校验动词）")

        let request = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: pairToken,
            payloadJSON: #"{"source":"url","value":"https://example.com/paired"}"#
        )
        let (body, response) = try await send(request)
        XCTAssertEqual(response.statusCode, 200, "pairToken 过 /capture")
        XCTAssertTrue(
            String(decoding: body, as: UTF8.self).contains(#""outcome":"created""#),
            "pairToken 路径的收录语义与主 token 无差别"
        )
    }

    /// BR3.5 同构扩展到双凭据：pairToken 错误 / 缺失 / 主 token 错误三种 401 字节级一致。
    func testPairToken401MatchesOtherUnauthorizedFormsByteForByte() async throws {
        try startRunningServer()
        let payloadJSON = #"{"source":"url","value":"https://example.com/401-forms"}"#
        let wrongPair = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: String(repeating: "f", count: 64),
            payloadJSON: payloadJSON
        )
        let missing = ServerFixtures.captureRequest(
            baseURL: baseURL, token: nil, payloadJSON: payloadJSON
        )
        let wrongMain = ServerFixtures.captureRequest(
            baseURL: baseURL,
            token: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
            payloadJSON: payloadJSON
        )

        let (wrongPairBody, wrongPairResponse) = try await send(wrongPair)
        let (missingBody, missingResponse) = try await send(missing)
        let (wrongMainBody, wrongMainResponse) = try await send(wrongMain)

        XCTAssertEqual(wrongPairResponse.statusCode, 401)
        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(wrongMainResponse.statusCode, 401)
        XCTAssertEqual(wrongPairBody, missingBody, "pairToken 错误与缺失 401 字节级一致（防探测）")
        XCTAssertEqual(wrongPairBody, wrongMainBody, "与主 token 路径的 401 字节级一致")
        XCTAssertEqual(
            wrongPairResponse.value(forHTTPHeaderField: "Content-Length"),
            missingResponse.value(forHTTPHeaderField: "Content-Length")
        )
        XCTAssertEqual(submitter.submitCount, 0, "任一 401 都不触达业务编排")
    }

    /// W1 重置语义：原子替换后旧 pairToken 立即失效（比对只读当前文件）。
    func testResetPairingInvalidatesOldTokenImmediately() async throws {
        try startRunningServer()
        let oldToken = try XCTUnwrap(pairStore.read())

        let (_, beforeReset) = try await send(healthRequest(token: oldToken))
        XCTAssertEqual(beforeReset.statusCode, 200, "前置：旧配对码可用")

        let newToken = pairStore.regenerate()
        XCTAssertNotEqual(newToken, oldToken, "重置必须轮换出全新配对码")

        let (_, oldAfterReset) = try await send(healthRequest(token: oldToken))
        XCTAssertEqual(oldAfterReset.statusCode, 401, "旧配对码即刻失效")
        let (_, newAfterReset) = try await send(healthRequest(token: newToken))
        XCTAssertEqual(newAfterReset.statusCode, 200, "新配对码即刻可用")
    }

    /// NFR7.11 存储面：pair.json 0600 属主独占；重置为原子替换——文件始终处于可解码终态。
    func testPairFileIsOwnerOnlyAndResetKeepsDecodableState() throws {
        try startRunningServer()

        let attributes = try FileManager.default.attributesOfItem(atPath: pairStore.fileURL.path)
        XCTAssertEqual(
            (attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600,
            "pair.json 权限必须 0600（配对码在文件里）"
        )
        let first = try XCTUnwrap(pairStore.read(), "start 已生成并落盘配对码")
        XCTAssertFalse(first.isEmpty)

        _ = pairStore.regenerate()
        let second = try XCTUnwrap(pairStore.read(), "重置是原子替换，读侧永远看到完整 JSON")
        XCTAssertNotEqual(first, second)
    }
}

// MARK: - /mcp 路由（Curator --mcp 转发进来的 JSON-RPC 交应用内 MCP 服务）

extension CaptureServerTests {
    private func mcpRequest(token: String?, body: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "mcp"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        request.httpBody = Data(body.utf8)
        return request
    }

    /// 主 token：请求原文交给应用内处理器，回包原样写回
    func testMCPRouteHandsLineToAppHandlerWithMainToken() async throws {
        server.mcpHandler = { line in "echo:\(line)" }
        try startRunningServer()
        let (body, response) = try await send(mcpRequest(token: directory.token, body: #"{"id":1}"#))
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), #"echo:{"id":1}"#)
    }

    /// 通知类消息（处理器回 nil）：204 无回包
    func testMCPRouteReturns204ForNotifications() async throws {
        server.mcpHandler = { _ in nil }
        try startRunningServer()
        let (body, response) = try await send(mcpRequest(token: directory.token, body: #"{"method":"x"}"#))
        XCTAssertEqual(response.statusCode, 204)
        XCTAssertTrue(body.isEmpty)
    }

    /// 配对码只够收录：/mcp 能改删整个资料库，扩展持有的配对码一律 401（与缺失 token 同一份字节）
    func testMCPRouteRejectsPairTokenWithIdenticalUnauthorized() async throws {
        var handled = false
        server.mcpHandler = { _ in
            handled = true
            return "should-not-run"
        }
        try startRunningServer()
        let pairToken = try XCTUnwrap(pairStore.read())

        let (pairBody, pairResponse) = try await send(mcpRequest(token: pairToken, body: "{}"))
        let (missingBody, missingResponse) = try await send(mcpRequest(token: nil, body: "{}"))
        XCTAssertEqual(pairResponse.statusCode, 401)
        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(pairBody, missingBody)
        XCTAssertFalse(handled, "鉴权失败不得进入处理器")
    }
}

// MARK: - 端点镜像：主端点必写，镜像（分享扩展的 App Group）写失败不拖垮通道

extension CaptureServerTests {
    func testMirrorWriteFailureDoesNotDegradeChannel() throws {
        server.stop()
        // 镜像指向不可写位置（父路径是一个普通文件）→ 写必失败
        let blocker = baseDir.appending(path: "blocker")
        try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: blocker)
        let mirror = ChannelDirectoryStore(baseURL: blocker.appending(path: "nested"))
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, mirrorStores: [mirror], pairTokenStore: pairStore
        )
        try startRunningServer()
        XCTAssertEqual(directoryStore.read(), directory, "主端点照常写入，通道 running")
        XCTAssertNil(mirror.read())
    }

    func testMirrorReceivesSameDirectoryAndIsDeletedOnStop() throws {
        server.stop()
        let mirror = ChannelDirectoryStore(baseURL: baseDir.appending(path: "mirror"))
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, mirrorStores: [mirror], pairTokenStore: pairStore
        )
        try startRunningServer()
        XCTAssertEqual(mirror.read(), directory)
        server.stop()
        XCTAssertNil(mirror.read(), "退出即失效对镜像同样成立（BR3.4）")
    }
}
