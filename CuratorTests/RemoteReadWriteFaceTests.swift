@testable import Curator
import XCTest

// MARK: - 手机写面契约用例（261122-android-share-capture，FR2.1/FR2.2/NFR1/NFR2）

/// 执行口径：写而不自跑——build.sh 门 A 收口执行（unit-test-instructions）。
/// 服务用例绑 127.0.0.1 随机端口真收发（沿用 RemoteReadTests/CaptureServerTests 模式）；
/// 收录编排用 ScriptedSubmitter 桩（真文件树落盘），move 用服务端资料库真走全链；
/// token 存储与资料库一律临时目录注入，零真实容器副作用。
/// 契约面：POST /api/v1/capture 与 /api/v1/move 两写路由（token + X-Curator: 1 双准入、
/// 限额沿用、响应与回环 /capture 同形、移动语义对齐 MCP move）+ GET 五端点回归不变。
@MainActor
final class RemoteReadWriteFaceTests: XCTestCase {
    private var baseDir: URL!
    private var library: WikiLibrary!
    private var tokenStore: RemoteReadTokenStore!
    private var submitter: ScriptedSubmitter!
    private var server: RemoteReadServer!
    private var session: URLSession!
    private var baseURL: URL!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-remote-write-\(UUID().uuidString)")
        library = WikiLibrary(
            root: baseDir.appending(path: "wiki"),
            proposalStore: PendingProposalStore(fileURL: baseDir.appending(path: "pending.jsonl"))
        )
        tokenStore = RemoteReadTokenStore(baseURL: baseDir.appending(path: "tokens"))
        submitter = ScriptedSubmitter(root: baseDir.appending(path: "wiki-capture"))
        // bindHost 注入回环：生产监听全部网卡、按来源地址准入，测试只绑回环保持封闭；
        // 网卡地址表钉成空表（不读测试机的真网卡；带地址表与连接方式的用例在 RemoteReadNetworkTests）
        server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            bindHost: { "127.0.0.1" },
            portProvider: { 0 },
            connectionMode: { .tailscale },
            addresses: { [] },
            defaultInterface: { nil },
            submitter: submitter
        )
        session = URLSession(configuration: .ephemeral)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: baseDir)
        super.tearDown()
    }

    // MARK: 搭建助手

    /// 真实起服（回环随机端口）并返回生效 token。
    @discardableResult
    private func startServer() throws -> String {
        let token = tokenStore.loadOrCreate()
        let result = server.start()
        guard case let .running(_, port) = result else {
            throw XCTSkip("回环端口不可绑（极端环境），留待空闲环境: \(result)")
        }
        baseURL = URL(string: "http://127.0.0.1:\(port)")!
        return token
    }

    /// 写面 capture 请求工厂：multipart 体复用 ServerFixtures（boundary 服务端无关）；
    /// channelHeader=false 用于通道头用例。
    private func captureRequest(
        token: String?,
        channelHeader: Bool = true,
        payloadJSON: String,
        imageBytes: Data? = nil
    ) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/capture"))
        request.httpMethod = "POST"
        request.setValue(
            "multipart/form-data; boundary=\(ServerFixtures.boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        if channelHeader {
            request.setValue("1", forHTTPHeaderField: "X-Curator")
        }
        request.httpBody = ServerFixtures.multipartBody(
            payloadJSON: payloadJSON, imageBytes: imageBytes
        )
        return request
    }

    /// 写面 move 请求工厂：JSON 体 {id, destDir}。
    private func moveRequest(
        token: String?,
        channelHeader: Bool = true,
        id: String,
        destDir: String
    ) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/move"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        if channelHeader {
            request.setValue("1", forHTTPHeaderField: "X-Curator")
        }
        request.httpBody = Data(#"{"id":"\#(id)","destDir":"\#(destDir)"}"#.utf8)
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        return try (data, XCTUnwrap(response as? HTTPURLResponse))
    }

    private func send(
        _ path: String, token: String?
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: URL(string: baseURL.absoluteString + path)!)
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        let (data, response) = try await session.data(for: request)
        return try (data, XCTUnwrap(response as? HTTPURLResponse))
    }

    /// 服务端资料库的条目工厂（move 用例走真文件树全链）。
    @discardableResult
    private func makeItem(
        id: String, title: String, dir: String? = "_inbox", body: String = "",
        image: String? = nil
    ) throws -> WikiItem {
        let draft = WikiItem(
            id: id,
            title: title,
            url: nil,
            type: .article,
            tags: [],
            description: nil,
            image: image,
            status: nil,
            body: body
        )
        return try library.create(draft, preferredDirectory: dir)
    }

    // MARK: 准入（FR2.1/NFR1：token 全局先于路由；通道头写路由叠加）

    /// 无/错 token 401 同构：与只读面同一份字节——写路由不额外泄露存在性。
    func testWriteFaceUnauthorizedResponsesAreByteIdentical() async throws {
        try startServer()
        let payloadJSON = #"{"source":"url","value":"https://example.com/write-401"}"#

        let (missingBody, missingResponse) = try await send(
            captureRequest(token: nil, payloadJSON: payloadJSON)
        )
        let (wrongBody, wrongResponse) = try await send(
            captureRequest(token: String(repeating: "f", count: 64), payloadJSON: payloadJSON)
        )

        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(wrongResponse.statusCode, 401)
        XCTAssertEqual(missingBody, wrongBody, "401 正文必须字节级一致（防探测）")
        XCTAssertEqual(
            missingResponse.value(forHTTPHeaderField: "Content-Length"),
            wrongResponse.value(forHTTPHeaderField: "Content-Length")
        )
        XCTAssertEqual(submitter.submitCount, 0, "401 不触达收录编排")
    }

    /// 缺 X-Curator 通道头（FR2.2 裁定 2）：token 正确仍拒——与 token 失败同一份 401 字节。
    func testCaptureRequiresChannelHeader() async throws {
        let token = try startServer()
        let payloadJSON = #"{"source":"url","value":"https://example.com/no-header"}"#

        let (body, response) = try await send(
            captureRequest(token: token, channelHeader: false, payloadJSON: payloadJSON)
        )
        let (tokenFailBody, _) = try await send(
            captureRequest(token: "deadbeef", payloadJSON: payloadJSON)
        )

        XCTAssertEqual(response.statusCode, 401, "写路由保留通道头语义（X-Curator: 1）")
        XCTAssertEqual(body, tokenFailBody, "通道头拒绝与 token 拒绝同构（防探测）")
        XCTAssertEqual(submitter.submitCount, 0)
    }

    /// move 同样要通道头（裁定 2）：缺失 → 401，与 token 失败字节一致。
    func testMoveRequiresChannelHeader() async throws {
        try makeItem(id: "a1b2c3d4", title: "通道头样例")
        let token = try startServer()

        let (body, response) = try await send(
            moveRequest(token: token, channelHeader: false, id: "a1b2c3d4", destDir: "开发")
        )
        let (tokenFailBody, _) = try await send(
            moveRequest(token: "deadbeef", id: "a1b2c3d4", destDir: "开发")
        )

        XCTAssertEqual(response.statusCode, 401)
        XCTAssertEqual(body, tokenFailBody, "move 的通道头拒绝与 token 拒绝同构")
        XCTAssertEqual(library.item(id: "a1b2c3d4")?.path.hasPrefix("_inbox"), true, "未触达移动")
    }

    // MARK: capture 端点（FR1.3/FR2.2/NFR2：协议复用，响应与回环 /capture 同形）

    /// 200 两态：created → existing（判重由真文件树承载，写面只转接共享管线）。
    func testCaptureRoundTripCreatedThenExisting() async throws {
        try startServer()
        let request = captureRequest(
            token: tokenStore.currentToken(),
            payloadJSON: #"{"source":"url","value":"https://example.com/write-face"}"#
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
            "同 URL 重发回 existing（FR1.5 判重如实告知）"
        )
        XCTAssertEqual(submitter.submitCount, 2, "每次请求恰一次编排转接")
    }

    /// image 超 10MB → 413（喂入途中即抛）：错误体与回环 /capture 同形（payload-too-large）。
    func testOversizedImageResponds413WithLoopbackBody() async throws {
        try startServer()
        let oversized = Data(repeating: 0xCD, count: MultipartParser.imageByteLimit + 1)
        let request = captureRequest(
            token: tokenStore.currentToken(),
            payloadJSON: #"{"source":"imageData","value":"超大图"}"#,
            imageBytes: oversized
        )

        let (body, response) = try await send(request)

        XCTAssertEqual(response.statusCode, 413)
        XCTAssertEqual(body, HTTPResponses.tooLargeBody, "错误体与回环 /capture 同形（协议复用）")
        XCTAssertEqual(
            Int(response.value(forHTTPHeaderField: "Content-Length") ?? ""), body.count,
            "响应体完整送达（先 413 再断连的定序证据）"
        )
        XCTAssertEqual(submitter.submitCount, 0, "超限不落盘不进编排")
    }

    /// 裁定 1 回归钉住：零 destDir 的 capture 仍落 `_inbox/`（回环面同形默认）。
    func testCaptureWithoutDestDirLandsInInbox() async throws {
        try startServer()
        let request = captureRequest(
            token: tokenStore.currentToken(),
            payloadJSON: #"{"source":"url","value":"https://example.com/no-dest"}"#
        )

        let (_, response) = try await send(request)

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(submitter.entries.count, 1)
        XCTAssertTrue(
            submitter.entries.first?.path.hasPrefix("_inbox/") == true,
            "不携带 destDir 必落 _inbox（既有通道语义零变化），实际：\(submitter.entries.first?.path ?? "")"
        )
    }

    /// 裁定 1：payload 携带 destDir 落指定目录（不存在则创建——与 move 同一口子）。
    func testCaptureWithDestDirLandsInSpecifiedDirectory() async throws {
        try startServer()
        let payloadJSON = #"{"source":"name","value":"手机分享条目","destDir":"开发/工具"}"#
        let request = captureRequest(token: tokenStore.currentToken(), payloadJSON: payloadJSON)

        let (_, response) = try await send(request)

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(submitter.entries.count, 1)
        XCTAssertTrue(
            submitter.entries.first?.path.hasPrefix("开发/工具/") == true,
            "携带 destDir 落指定目录，实际：\(submitter.entries.first?.path ?? "")"
        )
        var isDirectory: ObjCBool = false
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: baseDir.appending(path: "wiki-capture/开发/工具").path,
                isDirectory: &isDirectory
            ) && isDirectory.boolValue,
            "目录不存在则创建（唯一建目录口子与 move 同源）"
        )
    }

    /// 其余 POST 路径维持 404 姿态（NFR4：POST 仅限两写路由）。
    func testOtherPostPathsRespond404() async throws {
        let token = try startServer()

        for path in ["api/v1/tree", "api/v1/items", "api/v1/unknown", "api/v1/capture/extra"] {
            var request = URLRequest(url: baseURL.appending(path: path))
            request.httpMethod = "POST"
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
            request.setValue("1", forHTTPHeaderField: "X-Curator")
            let (body, response) = try await send(request)
            XCTAssertEqual(response.statusCode, 404, "POST \(path) 必须 404")
            XCTAssertEqual(body, RemoteReadResponses.notFoundBody)
        }
    }

    // MARK: move 端点（FR2.2：移动语义逐字对齐 MCP move）

    /// 200 建目录 + 移动：id 恒定不断链、内存投影就地更新（单写者全链）。
    func testMoveCreatesDirectoryAndKeepsIdConstant() async throws {
        let item = try makeItem(id: "a1b2c3d4", title: "待归位条目")
        let token = try startServer()

        let (body, response) = try await send(
            moveRequest(token: token, id: "a1b2c3d4", destDir: "开发/工具")
        )

        XCTAssertEqual(response.statusCode, 200)
        let result = try JSONDecoder().decode(RemoteReadModels.MoveResult.self, from: body)
        XCTAssertTrue(result.moved)
        XCTAssertTrue(result.path.hasPrefix("开发/工具/"), "path 为相对资料库根路径")
        XCTAssertTrue(result.path.hasSuffix("-a1b2c3d4.md"), "文件名保留 id（判重不断链）")

        var isDirectory: ObjCBool = false
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: library.root.appending(path: "开发/工具").path,
                isDirectory: &isDirectory
            ) && isDirectory.boolValue,
            "目录不存在则创建——MCP move 同一口子"
        )
        XCTAssertEqual(
            library.item(id: "a1b2c3d4")?.path, result.path,
            "内存投影就地更新（id 恒定，\(item.path) → \(result.path)）"
        )
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: library.root.appending(path: item.path).path
            ),
            "旧位置文件已移动（不是复制）"
        )
    }

    /// 拒绝面：`..` 穿越 / 绝对路径 / 坏 id / 缺字段 → 400 bad-request；条目不存在 → 404。
    func testMoveRejectsTraversalAbsolutePathAndMissingItem() async throws {
        try makeItem(id: "a1b2c3d4", title: "拒绝面样例")
        let token = try startServer()

        for destDir in ["../outside", "..", "/tmp/escape"] {
            let (body, response) = try await send(
                moveRequest(token: token, id: "a1b2c3d4", destDir: destDir)
            )
            XCTAssertEqual(response.statusCode, 400, "destDir「\(destDir)」必须拒绝")
            XCTAssertEqual(body, RemoteReadResponses.badRequestBody)
        }

        // 坏 id 形状（非 8 位小写 hex）整条拒绝 400
        let (badIDBody, badIDResponse) = try await send(
            moveRequest(token: token, id: "NOT-HEX", destDir: "开发")
        )
        XCTAssertEqual(badIDResponse.statusCode, 400)
        XCTAssertEqual(badIDBody, RemoteReadResponses.badRequestBody)

        // 条目不存在（id 形状合法但库里没有）→ 404（MCP not_found 同径）
        let (_, missingResponse) = try await send(
            moveRequest(token: token, id: "00000000", destDir: "开发")
        )
        XCTAssertEqual(missingResponse.statusCode, 404)

        // 全程未动源文件
        XCTAssertEqual(
            library.item(id: "a1b2c3d4")?.path.hasPrefix("_inbox/"), true,
            "拒绝路径一律不动文件"
        )
    }

    // MARK: GET 五端点回归（NFR4：写路由加入后读面行为不变）

    /// 写面在位时五端点照常：tree/items/item/search 200 JSON + images 下发库内字节。
    func testGetEndpointsRemainUnchangedWithWriteFace() async throws {
        try makeItem(id: "a1b2c3d4", title: "回归条目", dir: "开发", body: "提到 rust 的正文", image: "images/shot-a1b2c3d4.png")
        let imageBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])
        let imagesDir = baseDir.appending(path: "wiki/images")
        try FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try imageBytes.write(to: imagesDir.appending(path: "shot-a1b2c3d4.png"))
        let token = try startServer()

        let (treeBody, treeResponse) = try await send("/api/v1/tree", token: token)
        XCTAssertEqual(treeResponse.statusCode, 200)
        let tree = try JSONDecoder().decode(RemoteReadModels.TreeResponse.self, from: treeBody)
        XCTAssertEqual(tree.nodes.first?.name, "开发")

        let (itemsBody, itemsResponse) = try await send("/api/v1/items?page=1&pageSize=50", token: token)
        XCTAssertEqual(itemsResponse.statusCode, 200)
        XCTAssertTrue(String(decoding: itemsBody, as: UTF8.self).contains("回归条目"))

        let (detailBody, detailResponse) = try await send("/api/v1/items/a1b2c3d4", token: token)
        XCTAssertEqual(detailResponse.statusCode, 200)
        XCTAssertTrue(String(decoding: detailBody, as: UTF8.self).contains("提到 rust 的正文"))

        let (searchBody, searchResponse) = try await send("/api/v1/search?q=rust", token: token)
        XCTAssertEqual(searchResponse.statusCode, 200)
        XCTAssertTrue(String(decoding: searchBody, as: UTF8.self).contains("回归条目"))

        let (imageBody, imageResponse) = try await send("/api/v1/images/a1b2c3d4?kind=cover", token: token)
        XCTAssertEqual(imageResponse.statusCode, 200)
        XCTAssertEqual(imageBody, imageBytes)
    }
}
