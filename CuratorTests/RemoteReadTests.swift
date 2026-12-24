@testable import Curator
import RemoteLinkCore
import XCTest

// MARK: - 远程只读面契约用例（261122-android-viewer，FR1.1-FR1.5/NFR1/NFR2）

/// 执行口径：写而不自跑——build.sh 门 A 收口执行（unit-test-instructions）。
/// 服务用例绑 127.0.0.1 随机端口真收发（沿用 CaptureServerTests 模式）；
/// token 存储与资料库一律临时目录注入，零真实容器副作用。
@MainActor
final class RemoteReadTests: XCTestCase {
    private var baseDir: URL!
    private var library: WikiLibrary!
    private var tokenStore: RemoteReadTokenStore!
    private var server: RemoteReadServer!
    private var session: URLSession!
    private var baseURL: URL!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-remote-read-\(UUID().uuidString)")
        library = WikiLibrary(
            root: baseDir.appending(path: "wiki"),
            proposalStore: PendingProposalStore(fileURL: baseDir.appending(path: "pending.jsonl"))
        )
        tokenStore = RemoteReadTokenStore(baseURL: baseDir.appending(path: "tokens"))
        // 只听回环：真实的网依赖这台机器连着什么，测试必须封闭
        server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            networks: [LoopbackNetwork()],
            port: 0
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
    private func startServer() async throws -> String {
        let started = try await server.startForTest()
        baseURL = started.baseURL
        return started.token
    }

    /// GET 请求小工厂：path 含查询串原样拼接；token nil = 不带准入头。
    private func send(_ path: String, token: String?) async throws -> (Data, HTTPURLResponse) {
        let url = try XCTUnwrap(URL(string: baseURL.absoluteString + path))
        var request = URLRequest(url: url)
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        }
        let (data, response) = try await session.data(for: request)
        return try (data, XCTUnwrap(response as? HTTPURLResponse))
    }

    /// 条目工厂：真落盘（FileStore 原子写），与 UI/MCP 同一内存投影。
    @discardableResult
    private func makeItem(
        id: String,
        title: String,
        dir: String? = "_inbox",
        type: ItemType = .article,
        tags: [String] = [],
        body: String = "",
        url: String? = nil,
        status: ItemStatus? = nil,
        image: String? = nil
    ) throws -> WikiItem {
        let draft = WikiItem(
            id: id,
            title: title,
            url: url,
            type: type,
            tags: tags,
            description: nil,
            image: image,
            status: status,
            body: body
        )
        return try library.create(draft, preferredDirectory: dir)
    }

    // MARK: Step 1 · token 存储（FR1.4/NFR1）

    /// 存得下、读得回、覆盖得掉，权限位 0600（NFR1）
    func testTokenStoreRoundTripIsOwnerOnly() throws {
        XCTAssertNil(tokenStore.currentToken(), "没生成过")
        try tokenStore.save("first")
        try tokenStore.save("second")

        XCTAssertEqual(tokenStore.currentToken(), "second", "盘上即新值——旧 token 不再被读到")
        let attributes = try FileManager.default.attributesOfItem(atPath: tokenStore.fileURL.path)
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? -1
        XCTAssertEqual(permissions & 0o777, 0o600, "token 文件权限必须 0600")
    }

    /// 换成 remote-link 之前配对过的手机不用重新扫码：盘上的旧 token（64 位 hex）照用
    func testExistingTokenSurvivesTheUpgrade() async throws {
        let old = String(repeating: "0a", count: 32)
        let folder = tokenStore.fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"v":1,"token":"\#(old)"}"#.utf8).write(to: tokenStore.fileURL)

        let token = try await startServer()

        XCTAssertEqual(token, old)
        let (_, response) = try await send("/api/v1/tree", token: old)
        XCTAssertEqual(response.statusCode, 200)
    }

    // MARK: Step 2 · 纯函数层（FR1.2/FR1.3/NFR1）

    /// 分页参数钳制：缺省/非数/越界的唯一收敛口径（默认 50、上限 200、页码 ≥1）。
    func testPaginationClamping() {
        XCTAssertEqual(RemoteReadRouter.clampPage(nil), 1)
        XCTAssertEqual(RemoteReadRouter.clampPage("abc"), 1)
        XCTAssertEqual(RemoteReadRouter.clampPage("0"), 1)
        XCTAssertEqual(RemoteReadRouter.clampPage("-3"), 1)
        XCTAssertEqual(RemoteReadRouter.clampPage("7"), 7, "合法页码直通（越界由 paginate 收敛）")

        XCTAssertEqual(RemoteReadRouter.clampPageSize(nil), RemoteReadRouter.defaultPageSize)
        XCTAssertEqual(
            RemoteReadRouter.clampPageSize("abc"), RemoteReadRouter.defaultPageSize,
            "非数同缺省口径"
        )
        XCTAssertEqual(
            RemoteReadRouter.clampPageSize("0"), 1,
            "显式 0 钳到下界 1（钳制语义；缺省才取默认 50）"
        )
        XCTAssertEqual(RemoteReadRouter.clampPageSize("1000"), RemoteReadRouter.maxPageSize, "超上限钳到 200")
        XCTAssertEqual(RemoteReadRouter.clampPageSize("25"), 25)
    }

    /// paginate 边界：首页/次页/末页/越界页的 slice 与 meta（FR1.3 移动端口径）。
    func testPaginateBoundaries() {
        let list = Array(1 ... 5)

        let (first, firstMeta) = RemoteReadModels.paginate(list, page: 1, pageSize: 2)
        XCTAssertEqual(Array(first), [1, 2])
        XCTAssertEqual(firstMeta.total, 5)
        XCTAssertEqual(firstMeta.totalPages, 3)

        let (second, _) = RemoteReadModels.paginate(list, page: 2, pageSize: 2)
        XCTAssertEqual(Array(second), [3, 4])

        let (last, lastMeta) = RemoteReadModels.paginate(list, page: 3, pageSize: 2)
        XCTAssertEqual(Array(last), [5], "末页余量不足一整页")

        let (beyond, beyondMeta) = RemoteReadModels.paginate(list, page: 4, pageSize: 2)
        XCTAssertTrue(beyond.isEmpty, "越界页 = 空页")
        XCTAssertEqual(beyondMeta.total, 5, "meta 仍报真实总数")

        let (empty, emptyMeta) = RemoteReadModels.paginate([Int](), page: 1, pageSize: 50)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(emptyMeta.totalPages, 0, "空列表零页")
    }

    /// 路由分派：五端点解析 + 查询参数 percent-decode（中文目录直达 WikiQuery）。
    /// 请求格式不合法：同一个参数出现多次时抛错、由引擎回 400。
    /// 此前这里拿 Dictionary(uniqueKeysWithValues:) 转字典，遇到重复参数会让整个进程崩溃，而不是报错
    func testDuplicateQueryParameterIsAFormatError() throws {
        XCTAssertThrowsError(try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items?tag=a&tag=b")) { error in
            XCTAssertEqual(error as? RemoteReadRouter.RequestFormatError, .duplicateParameter("tag"))
        }
        XCTAssertThrowsError(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/source-items?source=dia&source=bilibili&shelf=x")
        )
        // 同一个参数只出现一次：照常成路
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items?tag=a&page=2"),
            .items(dir: nil, page: 2, pageSize: 50, filter: RemoteReadRouter.ItemFilter(tag: "a", starred: nil, status: nil))
        )
    }

    /// 同一个参数出现多次：端到端回 400、正文说明是哪个参数；进程不退出，之后的请求照常
    func testDuplicateQueryParameterResponds400() async throws {
        let token = try await startServer()

        let (body, response) = try await send("/api/v1/items?tag=a&tag=b", token: token)

        XCTAssertEqual(response.statusCode, 400)
        let text = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(text.contains(#""error":"bad-request""#), text)
        XCTAssertTrue(text.contains("tag"), "正文说明是哪个参数重复：\(text)")
    }

    func testRouteDispatch() throws {
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/tree"),
            .tree
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items"),
            .items(dir: nil, page: 1, pageSize: 50, filter: nil)
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items?dir=%E5%BC%80%E5%8F%91%2F%E5%B7%A5%E5%85%B7&page=3&pageSize=10"),
            .items(dir: "开发/工具", page: 3, pageSize: 10, filter: nil),
            "中文目录名经 percent-decode 后安全化（开发/工具）"
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items/a1b2c3d4"),
            .item(id: "a1b2c3d4")
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/search?q=hello%20world&page=2"),
            .search(query: "hello world", page: 2, pageSize: 50)
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/images/a1b2c3d4?kind=cover"),
            .image(id: "a1b2c3d4", kind: .cover)
        )
    }

    /// 路径安全与非 GET（NFR1/FR1.1；FR2.2 升级：POST 仅限两写路由）：目录穿越、
    /// 写方法越界（非 capture/move 的 POST）、未知路径、越命名空间一律拒绝。
    /// 261122-android-share-capture 契约升级：只读面 GET-only 姿态收敛为
    /// 「POST 仅限 /api/v1/capture 与 /api/v1/move」——不是放宽，是经批准的行为变更。
    func testRouteRejectsTraversalAndNonGET() throws {
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items?dir=..%2F..%2Fetc"),
            "dir 含 `..` 段必须整条拒绝"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items?dir=a%2F..%2Fb"),
            "中途 `..` 同样拒绝"
        )
        // 写路由两例外成路（FR2.2）；其余 POST 一律 nil → 404
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/capture"),
            .capture
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/move"),
            .move
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/tree"),
            "POST 仅限两写路由——tree 仍 404"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/capture/extra"),
            "写路由带多余段同样 404"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/unknown"),
            "未知路径 404"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/items/not-hex-id"),
            "id 形状（8 位小写 hex）先挡"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/health"),
            "不在 /api/v1/ 命名空间（与收录面零共享端点）"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/images/a1b2c3d4?kind=other"),
            "图片 kind 只认 cover|preview"
        )
    }

    // MARK: Step 3 · 监听与服务准入（FR1.1/NFR1）

    /// 配对码里是正在听的地址和生效的 token；固定端口不变，配对过的手机照样找得到
    func testPairingCodeCarriesTheRunningAddress() async throws {
        let token = try await startServer()

        let code = try XCTUnwrap(server.pairingCode)
        guard case let .ok(pairing) = PairingCode.decode(code) else { return XCTFail("配对码读不回来：\(code)") }
        XCTAssertEqual(pairing.token, token)
        XCTAssertEqual(pairing.endpoints.map(\.port), [server.runningPort])
        XCTAssertEqual(RemoteReadServer.fixedPort, 43181)
    }

    /// 几种网用的是同一个端口：一个进程要能在几个地址上同时听它
    func testListensOnSeveralAddressesWithOnePort() async throws {
        let listeners = RemoteReadListeners(handler: { _, _ in }, onCapture: nil, onMove: nil)
        let gate = Gate(token: "t", policy: LoopbackNetwork())
        let first = try await listeners.listen(on: XCTUnwrap(NetAddress("127.0.0.1")), port: 0, gate: gate)
        do {
            let second = try await listeners.listen(on: XCTUnwrap(NetAddress("::1")), port: first.port, gate: gate)
            XCTAssertEqual(second.port, first.port)
            await second.stop()
        } catch {
            XCTFail("第二个地址听不上：\(error)")
        }
        await first.stop()
    }

    /// 关掉再打开还在；连点几下以最后一下为准
    func testTogglingEndsInTheLastRequestedState() async throws {
        try await startServer()
        server.stop()
        server.start()
        server.stop()
        XCTAssertFalse(server.isRunning)
        server.start()

        let restarted = try await server.listeningForTest()
        baseURL = restarted.baseURL
        let (_, response) = try await send("/api/v1/tree", token: restarted.token)
        XCTAssertEqual(response.statusCode, 200)
    }

    /// token 三态准入（NFR1）：无 token / 错 token → 401，对 token → 200。
    func testTokenAdmissionThreeStates() async throws {
        try makeItem(id: "a1b2c3d4", title: "准入三态样例")
        let token = try await startServer()

        let (_, missing) = try await send("/api/v1/tree", token: nil)
        XCTAssertEqual(missing.statusCode, 401, "无 token 拒绝")

        let wrong = try await send("/api/v1/tree", token: String(repeating: "f", count: 64))
            .1
        XCTAssertEqual(wrong.statusCode, 401, "错 token 拒绝")

        let (body, correct) = try await send("/api/v1/tree", token: token)
        XCTAssertEqual(correct.statusCode, 200, "对 token 放行")
        XCTAssertFalse(body.isEmpty)
    }

    /// 401 同构（NFR1 防探测）：无 token 与错 token 的响应字节级一致。
    func testUnauthorizedResponsesAreByteIdentical() async throws {
        try makeItem(id: "a1b2c3d4", title: "同构 401 样例")
        let token = try await startServer()

        let (missingBody, missingResponse) = try await send("/api/v1/tree", token: nil)
        let (wrongBody, wrongResponse) = try await send("/api/v1/tree", token: "deadbeef")

        XCTAssertEqual(missingResponse.statusCode, 401)
        XCTAssertEqual(wrongResponse.statusCode, 401)
        XCTAssertEqual(missingBody, wrongBody, "401 正文必须字节级一致（防探测）")
        XCTAssertEqual(
            missingResponse.value(forHTTPHeaderField: "Content-Length"),
            wrongResponse.value(forHTTPHeaderField: "Content-Length"),
            "Content-Length 一致"
        )
    }

    /// 再生成即吊销的端到端（FR1.4）：refreshToken 后旧 token 下一请求即 401、新 token 放行。
    func testRefreshTokenRevokesOldTokenEndToEnd() async throws {
        try makeItem(id: "a1b2c3d4", title: "吊销样例")
        let oldToken = try await startServer()

        await server.refreshToken().value
        let renewed = try await server.listeningForTest(staleToken: oldToken)
        baseURL = renewed.baseURL
        let newToken = renewed.token

        let (_, revoked) = try await send("/api/v1/tree", token: oldToken)
        XCTAssertEqual(revoked.statusCode, 401, "旧 token 吊销后必须 401")

        let (_, refreshed) = try await send("/api/v1/tree", token: newToken)
        XCTAssertEqual(refreshed.statusCode, 200, "新 token 放行")
    }

    // MARK: Step 4 · 读端点接线（FR1.2/FR1.3/FR1.5/NFR2）

    /// 树端点：真实目录层级 + 计数（含子目录聚合；_inbox 不入树——WikiTree 同口径）。
    func testTreeEndpointReturnsHierarchy() async throws {
        try makeItem(id: "a1b2c3d4", title: "条目一", dir: "开发/工具")
        try makeItem(id: "b2c3d4e5", title: "条目二", dir: "开发")
        try makeItem(id: "c3d4e5f6", title: "条目三", dir: "_inbox")
        let token = try await startServer()

        let (data, response) = try await send("/api/v1/tree", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let tree = try JSONDecoder().decode(RemoteReadModels.TreeResponse.self, from: data)
        XCTAssertEqual(tree.nodes.count, 1, "顶层只有「开发」")
        let dev = try XCTUnwrap(tree.nodes.first)
        XCTAssertEqual(dev.name, "开发")
        XCTAssertEqual(dev.count, 2, "计数含子目录条目")
        XCTAssertEqual(dev.children.map(\.name), ["工具"], "子目录递归下发")
        XCTAssertEqual(dev.children.first?.count, 1)
        XCTAssertFalse(
            tree.nodes.contains { $0.name == "_inbox" },
            "_inbox 不入树（与 Mac 侧栏同口径）"
        )
    }

    /// items 分页（FR1.3）：首页/次页/越界页真收发，口径不受 MCP 截断约束。
    func testItemsPaginationFirstSecondAndBeyondLast() async throws {
        for index in 0 ..< 5 {
            try makeItem(id: String(format: "%08x", UInt32(index)), title: "分页条目 \(index)")
        }
        let token = try await startServer()

        let first = try await itemsPage(page: 1, pageSize: 2, token: token)
        XCTAssertEqual(first.items.count, 2)
        XCTAssertEqual(first.page.total, 5)
        XCTAssertEqual(first.page.totalPages, 3)

        let second = try await itemsPage(page: 2, pageSize: 2, token: token)
        XCTAssertEqual(second.items.count, 2)

        let beyond = try await itemsPage(page: 9, pageSize: 2, token: token)
        XCTAssertTrue(beyond.items.isEmpty, "越界页空页而非错误")
        XCTAssertEqual(beyond.page.total, 5, "meta 仍报真实总数")
    }

    /// 目录过滤：dir=开发/工具 命中该目录及子目录（WikiQuery.directoryMatches 同语义）。
    func testItemsDirectoryFilter() async throws {
        try makeItem(id: "a1b2c3d4", title: "工具条目", dir: "开发/工具")
        try makeItem(id: "b2c3d4e5", title: "开发条目", dir: "开发")
        try makeItem(id: "c3d4e5f6", title: "收件箱条目", dir: "_inbox")
        let token = try await startServer()

        let page = try await itemsPage(
            path: "/api/v1/items?dir=%E5%BC%80%E5%8F%91&page=1&pageSize=50",
            token: token
        )
        XCTAssertEqual(page.items.count, 2, "开发（含子目录工具）两条；_inbox 不入")
    }

    /// 详情端点（FR1.2）：frontmatter 元数据 + 正文 markdown 原样；不存在 404。
    func testItemDetailFormat() async throws {
        try makeItem(
            id: "a1b2c3d4",
            title: "详情样例",
            dir: "开发",
            tags: ["swift", "网络"],
            body: "## 正文标题\n\n正文内容。",
            url: "https://example.com/detail",
            status: .using
        )
        let token = try await startServer()

        let (data, response) = try await send("/api/v1/items/a1b2c3d4", token: token)
        XCTAssertEqual(response.statusCode, 200)
        let detail = try JSONDecoder().decode(RemoteReadModels.ItemDetail.self, from: data)
        XCTAssertEqual(detail.title, "详情样例")
        XCTAssertEqual(detail.tags, ["swift", "网络"])
        XCTAssertEqual(detail.body, "## 正文标题\n\n正文内容。", "正文原样不重写")
        XCTAssertEqual(detail.url, "https://example.com/detail")
        XCTAssertEqual(detail.status, "using", "状态四段 rawValue 直下")
        XCTAssertEqual(detail.type, "article")

        let (_, missing) = try await send("/api/v1/items/00000000", token: token)
        XCTAssertEqual(missing.statusCode, 404, "不存在的条目 404")
    }

    /// 搜索端点（FR1.3/FR3）：WikiQuery 权重语义——标题命中排正文命中前。
    func testSearchFollowsWikiQueryWeights() async throws {
        try makeItem(id: "a1b2c3d4", title: "普通笔记", dir: "_inbox", body: "提到 rust 的正文")
        try makeItem(id: "b2c3d4e5", title: "rust 入门", dir: "_inbox", body: "别的词")
        try makeItem(id: "c3d4e5f6", title: "第三条", dir: "_inbox", body: "无关内容")
        let token = try await startServer()

        let (data, response) = try await send("/api/v1/search?q=rust", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let search = try JSONDecoder().decode(RemoteReadModels.SearchResponse.self, from: data)
        XCTAssertEqual(search.items.count, 2, "两条命中；无关条目不返")
        XCTAssertEqual(search.items.first?.title, "rust 入门", "标题命中（权重 100）排正文命中（权重 10）前")
        XCTAssertEqual(search.page.total, 2)
    }

    /// 图片端点（FR1.2/FR4.1）：库内路径字节下发 + Content-Type；无图条目 404。
    func testImageEndpointServesLibraryBytesOnly() async throws {
        let imageBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])
        let imagesDir = baseDir.appending(path: "wiki/images")
        try FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try imageBytes.write(to: imagesDir.appending(path: "shot-a1b2c3d4.png"))
        try makeItem(id: "a1b2c3d4", title: "有图条目", image: "images/shot-a1b2c3d4.png")
        try makeItem(id: "b2c3d4e5", title: "无图条目")
        let token = try await startServer()

        let (bytes, hitResponse) = try await send("/api/v1/images/a1b2c3d4?kind=cover", token: token)
        XCTAssertEqual(hitResponse.statusCode, 200)
        XCTAssertEqual(bytes, imageBytes, "库内图片字节原样下发")
        XCTAssertEqual(hitResponse.value(forHTTPHeaderField: "Content-Type"), "image/png")

        let (_, noImage) = try await send("/api/v1/images/b2c3d4e5?kind=cover", token: token)
        XCTAssertEqual(noImage.statusCode, 404, "无本地图条目 404（远程封面不经此端点）")
    }

    // MARK: items 页解码助手

    private func itemsPage(
        page: Int,
        pageSize: Int,
        token: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> RemoteReadModels.ItemsResponse {
        let path = "/api/v1/items?page=\(page)&pageSize=\(pageSize)"
        return try await itemsPage(path: path, token: token, file: file, line: line)
    }

    private func itemsPage(
        path: String,
        token: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> RemoteReadModels.ItemsResponse {
        let (data, response) = try await send(path, token: token)
        XCTAssertEqual(response.statusCode, 200, file: file, line: line)
        return try JSONDecoder().decode(RemoteReadModels.ItemsResponse.self, from: data)
    }
}

// MARK: - 侧栏接口（2026-11-29：手机抽屉与 Mac 侧栏同构）

extension RemoteReadTests {
    /// 路由：GET /api/v1/sidebar 成路；带多余段 / POST 不成路（404 同构，NFR1）。
    func testSidebarRouteDispatch() throws {
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/sidebar"),
            .sidebar
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/sidebar/extra"),
            "带多余段不成路"
        )
        XCTAssertNil(
            try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/sidebar"),
            "POST 仅限两写路由——sidebar 仍 404"
        )
    }

    /// 路由：GET /api/v1/sources 成路；带多余段 / POST 不成路。
    func testSourcesRouteDispatch() throws {
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/sources"),
            .sources
        )
        XCTAssertNil(try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/sources/bilibili"), "带多余段不成路")
        XCTAssertNil(try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/sources"), "POST 仅限两写路由")
    }

    /// source-items：source 与 shelf 经查询参数传（清单 id 里有冒号、#、/ 等，不能放进路径段），分页缺省同条目列表。
    func testSourceItemsRouteIsParsed() throws {
        XCTAssertEqual(
            try RemoteReadRouter.route(
                method: "GET",
                rawTarget: "/api/v1/source-items?source=dia&shelf=dia%3Abookmarks%3AProfile%201%2310&page=2&pageSize=20"
            ),
            .sourceItems(source: .dia, shelf: "dia:bookmarks:Profile 1#10", page: 2, pageSize: 20)
        )
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/source-items?source=bilibili&shelf=bilibili:watchlater"),
            .sourceItems(source: .bilibili, shelf: "bilibili:watchlater", page: 1, pageSize: 50)
        )
    }

    /// source-items 缺 source / source 非法 / 缺 shelf / shelf 为空：整条不成路。
    func testSourceItemsRouteNeedsSourceAndShelf() throws {
        for target in [
            "/api/v1/source-items",
            "/api/v1/source-items?shelf=bilibili:watchlater",
            "/api/v1/source-items?source=xxx&shelf=bilibili:watchlater",
            "/api/v1/source-items?source=Bilibili&shelf=bilibili:watchlater",
            "/api/v1/source-items?source=bilibili",
            "/api/v1/source-items?source=bilibili&shelf=",
        ] {
            XCTAssertNil(try RemoteReadRouter.route(method: "GET", rawTarget: target), target)
        }
    }
}
