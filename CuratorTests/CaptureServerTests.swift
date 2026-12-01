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
        baseURL: URL, authorized: Bool = true, hostOverride: String? = nil,
        payloadJSON: String, imageBytes: Data? = nil
    ) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "capture"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if authorized {
            request.setValue("1", forHTTPHeaderField: "X-Curator")
        }
        if let hostOverride {
            // rebinding 形态复现:通道头正确但 Host 带外部域名
            request.setValue(hostOverride, forHTTPHeaderField: "Host")
        }
        request.httpBody = multipartBody(payloadJSON: payloadJSON, imageBytes: imageBytes)
        return request
    }
}

// MARK: - CaptureServer 回环全景（W3/W4 / BR3.4-3.7 / T7①④）

@MainActor final class CaptureServerTests: XCTestCase {
    private var baseDir: URL!
    private var directoryStore: ChannelDirectoryStore!
    private var submitter: ScriptedSubmitter!
    private var server: CaptureServer!
    private var directory: ChannelDirectory!
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-u3-server-\(UUID().uuidString)")
        directoryStore = ChannelDirectoryStore(baseURL: baseDir)
        submitter = ScriptedSubmitter(root: baseDir.appending(path: "wiki"))
        // 测试注入随机端口保持封闭：生产默认已是固定端口（独立用例钉），
        // 若真跑时正式版占着 43180 会连坐一片——{ 0 } 回到系统分配
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, portProvider: { 0 }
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

    /// BR3.5（零配对版）：三类拒绝——通道头缺失 / 通道头错值 / Host 异常
    /// （rebinding 形态）——401 响应字节级一致（状态码+正文+Content-Length）。
    func testUnauthorizedResponsesAreByteIdentical() async throws {
        try startRunningServer()
        let payloadJSON = #"{"source":"url","value":"https://example.com/401-forms"}"#

        let missing = ServerFixtures.captureRequest(
            baseURL: baseURL, authorized: false, payloadJSON: payloadJSON
        )
        var wrongValue = ServerFixtures.captureRequest(
            baseURL: baseURL, authorized: false, payloadJSON: payloadJSON
        )
        wrongValue.setValue("2", forHTTPHeaderField: "X-Curator")
        let foreignHost = ServerFixtures.captureRequest(
            baseURL: baseURL, hostOverride: "evil.example.com", payloadJSON: payloadJSON
        )

        let (missingBody, missingResponse) = try await send(missing)
        let (wrongBody, wrongResponse) = try await send(wrongValue)
        let (foreignBody, foreignResponse) = try await send(foreignHost)

        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(wrongResponse.statusCode, 401)
        XCTAssertEqual(foreignResponse.statusCode, 401, "Host 校验挡下 rebinding 形态")
        XCTAssertEqual(missingBody, wrongBody, "401 正文必须字节级一致（防探测）")
        XCTAssertEqual(missingBody, foreignBody, "与 Host 拒绝路径字节级一致")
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
            payloadJSON: #"{"source":"url","value":"https://example.com/boom"}"#
        )
        let (_, failureResponse) = try await send(failing)
        XCTAssertEqual(failureResponse.statusCode, 500)

        // running --请求处理异常--> running：下一请求照常服务
        submitter.behavior = .passthrough
        var health = URLRequest(url: baseURL.appending(path: "health"))
        health.setValue("1", forHTTPHeaderField: "X-Curator")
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

    /// 零配对通道：生产默认绑 ChannelConstants.fixedPort（扩展凭常量直连，
    /// 服务端同源对齐见 ChannelConstants.fixedPort 注释）。
    /// 固定端口可能被正在运行的正式版占用——跳过而非误红（测试封闭性优先）。
    func testDefaultPortIsFixedChannelPort() throws {
        let fixedServer = CaptureServer(
            submitter: submitter, directoryStore: directoryStore
        )
        defer { fixedServer.stop() }
        let result = fixedServer.start()
        guard case let .running(fixedDirectory) = result else {
            throw XCTSkip("固定端口被占用（正式版可能在运行），留待空闲环境")
        }
        XCTAssertEqual(fixedDirectory.port, Int(ChannelConstants.fixedPort), "默认绑固定端口")
        XCTAssertEqual(fixedDirectory.pid, Int(ProcessInfo.processInfo.processIdentifier))
    }

    /// BR3.4 生命周期：start 写目录（与 running 结果一致）→ stop 删除；
    /// 重启 token 轮换（stale token 不得复用——主 token 守 /mcp，仍按此生命周期）。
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

    /// NFR7.7（注入 { 0 } 口径）：注入随机端口时拿系统分配的临时端口——
    /// 固定端口的生产行为由上方 testDefaultPortIsFixedChannelPort 钉。
    func testBoundPortIsLoopbackEphemeral() {
        let result = server.start()
        guard case let .running(directory) = result else {
            return XCTFail("正常启动必须 running")
        }
        XCTAssertGreaterThan(directory.port, 1024, "系统分配的随机临时端口")
        XCTAssertNotEqual(directory.port, 80)
        XCTAssertEqual(directory.pid, Int(ProcessInfo.processInfo.processIdentifier))
    }

    // MARK: 零配对通道准入（2026-11-20：X-Curator 通道头 + Host 校验）

    /// 健康检查请求的小工厂：authorized=false 即不带通道头。
    private func healthRequest(authorized: Bool = true) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "health"))
        if authorized {
            request.setValue("1", forHTTPHeaderField: "X-Curator")
        }
        return request
    }

    /// C4（零配对版）：/health 同样要通道头——匿名 401、带 X-Curator: 1 → 200 ok。
    func testHealthEndpointRequiresChannelHeader() async throws {
        try startRunningServer()

        let (_, anonymousResponse) = try await send(healthRequest(authorized: false))
        XCTAssertEqual(anonymousResponse.statusCode, 401)

        let (body, authorizedResponse) = try await send(healthRequest())
        XCTAssertEqual(authorizedResponse.statusCode, 200)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), "ok")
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

    /// 零配对准入只够收录：/mcp 能改删整个资料库，仅通道头（无主 token）一律 401
    /// （与缺失 token 同一份字节）。
    func testMCPRouteRequiresMainTokenWithIdenticalUnauthorized() async throws {
        var handled = false
        server.mcpHandler = { _ in
            handled = true
            return "should-not-run"
        }
        try startRunningServer()

        var channelOnly = mcpRequest(token: nil, body: "{}")
        channelOnly.setValue("1", forHTTPHeaderField: "X-Curator")
        let (channelOnlyBody, channelOnlyResponse) = try await send(channelOnly)
        let (missingBody, missingResponse) = try await send(mcpRequest(token: nil, body: "{}"))
        XCTAssertEqual(channelOnlyResponse.statusCode, 401)
        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(channelOnlyBody, missingBody)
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
            submitter: submitter, directoryStore: directoryStore, mirrorStores: [mirror],
            portProvider: { 0 }
        )
        try startRunningServer()
        XCTAssertEqual(directoryStore.read(), directory, "主端点照常写入，通道 running")
        XCTAssertNil(mirror.read())
    }

    func testMirrorReceivesSameDirectoryAndIsDeletedOnStop() throws {
        server.stop()
        let mirror = ChannelDirectoryStore(baseURL: baseDir.appending(path: "mirror"))
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, mirrorStores: [mirror],
            portProvider: { 0 }
        )
        try startRunningServer()
        XCTAssertEqual(mirror.read(), directory)
        server.stop()
        XCTAssertNil(mirror.read(), "退出即失效对镜像同样成立（BR3.4）")
    }
}

// MARK: - 回包里的条目编号（2026-11-29：手机端收藏完要用它直接打开库里那条的详情）

extension CaptureServerTests {
    func testOutcomeBodyCarriesTheLibraryItemID() throws {
        let item = WikiItem(id: "a1b2c3d4", title: "标题", url: "https://example.com/a", type: .article)
        let cases: [(outcome: WikiCaptureOutcome, name: String)] = [
            (.created(item, degradedMetadata: false), "created"),
            (.existing(item), "existing"),
        ]
        for testCase in cases {
            let body = CaptureRequestPipeline.outcomeBody(testCase.outcome)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(object["outcome"] as? String, testCase.name)
            let itemObject = try XCTUnwrap(object["item"] as? [String: Any])
            XCTAssertEqual(itemObject["id"] as? String, "a1b2c3d4", "\(testCase.name) 两态都带编号")
        }
    }
}
