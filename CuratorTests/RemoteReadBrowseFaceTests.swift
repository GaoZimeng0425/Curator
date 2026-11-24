@testable import Curator
import XCTest

// MARK: - 只读面浏览维度契约用例（261122-android-share-capture 增补批，FR4.1）

/// 执行口径：写而不自跑——build.sh 门 A 收口执行（unit-test-instructions）。
/// 服务用例绑 127.0.0.1 随机端口真收发（沿用 RemoteReadTests 同套模式）；
/// token 存储与资料库一律临时目录注入，零真实容器副作用。
/// 契约面：items 过滤参数（tag/starred/status，与分页正交）+ GET /api/v1/tags
/// （标签全集+计数降序）——既有 GET 五端点形状零变化（过滤是纯新增查询参数）。
@MainActor
final class RemoteReadBrowseFaceTests: XCTestCase {
    private var baseDir: URL!
    private var library: WikiLibrary!
    private var tokenStore: RemoteReadTokenStore!
    private var server: RemoteReadServer!
    private var session: URLSession!
    private var baseURL: URL!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-remote-browse-\(UUID().uuidString)")
        library = WikiLibrary(
            root: baseDir.appending(path: "wiki"),
            proposalStore: PendingProposalStore(fileURL: baseDir.appending(path: "pending.jsonl"))
        )
        tokenStore = RemoteReadTokenStore(baseURL: baseDir.appending(path: "tokens"))
        // hostProvider 注入回环：tailnet 发现依赖真机 Tailscale，测试必须封闭
        server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            hostProvider: { "127.0.0.1" },
            portProvider: { 0 }
        )
        session = URLSession(configuration: .ephemeral)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: baseDir)
        super.tearDown()
    }

    // MARK: 搭建助手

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
        tags: [String] = [],
        starred: Bool = false,
        status: ItemStatus? = nil
    ) throws -> WikiItem {
        let draft = WikiItem(
            id: id,
            title: title,
            url: nil,
            type: .article,
            tags: tags,
            starred: starred,
            description: nil,
            status: status,
            body: ""
        )
        return try library.create(draft, preferredDirectory: dir)
    }

    private func decodeItems(_ body: Data) throws -> RemoteReadModels.ItemsResponse {
        try JSONDecoder().decode(RemoteReadModels.ItemsResponse.self, from: body)
    }

    // MARK: tag 过滤（FR4.1）

    /// tag=精确匹配：只回带该标签的条目；total = 过滤后全集计数（与分页正交）。
    func testTagFilterReturnsOnlyMatchingItems() async throws {
        try makeItem(id: "a1b2c3d4", title: "rust 文章", tags: ["rust", "入门"])
        try makeItem(id: "b2c3d4e5", title: "swift 文章", tags: ["swift"])
        try makeItem(id: "c3d4e5f6", title: "无标签笔记")
        let token = try startServer()

        let (body, response) = try await send("/api/v1/items?tag=rust", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let decoded = try decodeItems(body)
        XCTAssertEqual(decoded.items.map(\.id), ["a1b2c3d4"], "tag 精确匹配（含多标签条目）")
        XCTAssertEqual(decoded.page.total, 1, "total 为过滤后全集计数")
    }

    /// 过滤无命中：200 空页（不是 404）——与既有空目录语义一致。
    func testFilterWithNoMatchesReturnsEmptyPage() async throws {
        try makeItem(id: "a1b2c3d4", title: "仅一条", tags: ["rust"])
        let token = try startServer()

        for query in ["tag=nosuch", "starred=true", "status=using"] {
            let (body, response) = try await send("/api/v1/items?\(query)", token: token)
            XCTAssertEqual(response.statusCode, 200, "\(query) 无命中也回 200")
            let decoded = try decodeItems(body)
            XCTAssertTrue(decoded.items.isEmpty, "\(query) 应无条目")
            XCTAssertEqual(decoded.page.total, 0)
        }
    }

    // MARK: starred 过滤（FR4.1）

    /// starred 双向语义：true 只回星标；false 只回未星标（不是「忽略该键」）。
    func testStarredFilterTrueAndFalseSemantics() async throws {
        try makeItem(id: "a1b2c3d4", title: "星标条目", starred: true)
        try makeItem(id: "b2c3d4e5", title: "普通条目", starred: false)
        let token = try startServer()

        let (trueBody, _) = try await send("/api/v1/items?starred=true", token: token)
        let trueDecoded = try decodeItems(trueBody)
        XCTAssertEqual(trueDecoded.items.map(\.id), ["a1b2c3d4"], "starred=true 只回星标")

        let (falseBody, _) = try await send("/api/v1/items?starred=false", token: token)
        let falseDecoded = try decodeItems(falseBody)
        XCTAssertEqual(falseDecoded.items.map(\.id), ["b2c3d4e5"], "starred=false 只回未星标")
    }

    // MARK: status 过滤（FR4.1）

    /// status 只认四值枚举：合法值精确命中；未设置（nil）的条目不属于任何状态段。
    func testStatusFilterMatchesEnumValue() async throws {
        try makeItem(id: "a1b2c3d4", title: "在用", status: .using)
        try makeItem(id: "b2c3d4e5", title: "想试", status: .wants)
        try makeItem(id: "c3d4e5f6", title: "未设置状态")
        let token = try startServer()

        let (body, _) = try await send("/api/v1/items?status=using", token: token)
        let decoded = try decodeItems(body)
        XCTAssertEqual(decoded.items.map(\.id), ["a1b2c3d4"], "status 命中且 nil 状态条目不入段")
    }

    /// 非法值忽略该键（不整条拒）：status=weird / starred=weird 与无参数同响应形状。
    func testInvalidFilterValuesAreIgnored() async throws {
        try makeItem(id: "a1b2c3d4", title: "条目一", tags: ["rust"])
        try makeItem(id: "b2c3d4e5", title: "条目二", starred: true)
        let token = try startServer()

        let (baseline, _) = try await send("/api/v1/items", token: token)
        let baselineDecoded = try decodeItems(baseline)
        XCTAssertEqual(baselineDecoded.items.count, 2)

        for query in ["status=weird", "starred=maybe", "status=", "tag=%20"] {
            let (body, response) = try await send("/api/v1/items?\(query)", token: token)
            XCTAssertEqual(response.statusCode, 200, "\(query) 非法值不拒整条")
            let decoded = try decodeItems(body)
            XCTAssertEqual(
                Set(decoded.items.map(\.id)),
                Set(baselineDecoded.items.map(\.id)),
                "\(query) 应忽略该键（等价无过滤）"
            )
        }
    }

    // MARK: 过滤与目录/分页叠乘（FR4.1：与分页正交）

    /// dir+tag 叠乘（目录过滤后再过滤标签）；pageSize 切片以过滤后全集为准。
    func testFilterComposesWithDirectoryAndPagination() async throws {
        try makeItem(id: "a1b2c3d4", title: "开发里的 rust", dir: "开发", tags: ["rust"])
        try makeItem(id: "b2c3d4e5", title: "开发里的 swift", dir: "开发", tags: ["swift"])
        try makeItem(id: "c3d4e5f6", title: "收件箱里的 rust", dir: "_inbox", tags: ["rust"])
        let token = try startServer()

        let (scoped, _) = try await send("/api/v1/items?dir=开发&tag=rust", token: token)
        let scopedDecoded = try decodeItems(scoped)
        XCTAssertEqual(scopedDecoded.items.map(\.id), ["a1b2c3d4"], "dir+tag 叠乘")
        XCTAssertEqual(scopedDecoded.page.total, 1)

        let (paged, _) = try await send("/api/v1/items?tag=rust&pageSize=1&page=2", token: token)
        let pagedDecoded = try decodeItems(paged)
        XCTAssertEqual(pagedDecoded.page.total, 2, "total 为过滤后全集（2 条 rust）")
        XCTAssertEqual(pagedDecoded.items.count, 1, "pageSize=1 第 2 页恰 1 条")
        XCTAssertEqual(pagedDecoded.page.totalPages, 2)
    }

    // MARK: tags 端点（FR4.1：标签全集+计数降序）

    /// 计数跨目录全库聚合、count 降序；同数按字典序（顺序确定）。
    func testTagsEndpointCountsDescending() async throws {
        try makeItem(id: "a1b2c3d4", title: "一", dir: "开发", tags: ["rust", "工具"])
        try makeItem(id: "b2c3d4e5", title: "二", dir: "_inbox", tags: ["rust", "入门"])
        try makeItem(id: "c3d4e5f6", title: "三", tags: ["rust"])
        let token = try startServer()

        let (body, response) = try await send("/api/v1/tags", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let decoded = try JSONDecoder().decode(RemoteReadModels.TagsResponse.self, from: body)
        // rust×3 居首；工具/入门各 1 同数按字典序（入门 < 工具）
        XCTAssertEqual(decoded.tags.map(\.tag), ["rust", "入门", "工具"], "count 降序，同数字典序")
        XCTAssertEqual(decoded.tags.first?.count, 3)
    }

    /// 纯函数直测：tagCounts 空库/空标签条目 → 空聚合（端点 200 空列表同径）。
    func testTagCountsPureFunctionOnEmptyInput() {
        XCTAssertTrue(
            RemoteReadModels.tagCounts(of: []).isEmpty,
            "空库 → 空标签集"
        )
    }
}
