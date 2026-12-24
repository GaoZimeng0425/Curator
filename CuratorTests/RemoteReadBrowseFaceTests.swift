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
        // bindHost 注入回环：生产监听全部网卡、按来源地址准入，测试只绑回环保持封闭；
        // 网卡地址表钉成空表（不读测试机的真网卡；带地址表与连接方式的用例在 RemoteReadNetworkTests）
        server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            bindHost: { "127.0.0.1" },
            portProvider: { 0 },
            connectionMode: { .tailscale },
            addresses: { [] },
            defaultInterface: { nil }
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

// MARK: - 侧栏与来源列表（2026-11-29：手机抽屉与 Mac 侧栏同构；来源目录 = Mac「同步」保存下来的列表）

extension RemoteReadBrowseFaceTests {
    /// 换一个带保存列表的服务端再起（来源列表两个端点的用例用）；不传 = 两个来源都没同步过
    private func startServer(
        saving snapshots: [SourceSection: SourceSnapshot],
        states: [SourceSection: RemoteReadModels.SourceSyncState] = [:]
    ) throws -> String {
        server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            bindHost: { "127.0.0.1" },
            portProvider: { 0 },
            connectionMode: { .tailscale },
            addresses: { [] },
            defaultInterface: { nil },
            sourceSnapshots: { snapshots[$0] },
            sourceStates: { states[$0] ?? .init() }
        )
        return try startServer()
    }

    /// 一份 Dia 快照：「Develop」两页条目 + 空的「打开的网址」
    private func diaSnapshot() -> SourceSnapshot {
        SourceSnapshot(
            syncedAt: Date(timeIntervalSince1970: 1_760_000_000),
            shelves: [
                SourceSnapshot.Shelf(
                    shelf: SourceShelf(kind: .diaBookmarks(folderID: "Profile 1#10"), title: "Develop", count: 2),
                    items: [
                        SourceItem(tab: DiaTab(id: "t1", profile: "Develop", title: "在库里的", url: "https://example.com/in-lib", isPinned: false)),
                        SourceItem(tab: DiaTab(id: "t2", profile: "Develop", title: "不在库的", url: "https://example.com/not-in-lib", isPinned: false)),
                    ]
                ),
                SourceSnapshot.Shelf(shelf: SourceShelf(kind: .diaOpenTabs, count: 0), items: []),
            ]
        )
    }

    /// sidebar 响应与 Mac 侧栏自上而下同序：scopes 各行的 id / title / 次序与各项计数（微信文章在来源目录之后，
    /// 与 Mac 侧栏顶部一排同序）；「目录」组 = tree 同口径（_inbox 不入树，count 含子目录；「微信文章」不在这里给——
    /// 它在 scopes 里）；「标签」组 = topTags。
    func testSidebarResponseMirrorsMacSidebar() async throws {
        try makeItem(id: "a1b2c3d4", title: "收藏夹视频", dir: "AI", tags: ["B站收藏夹/默认收藏夹"])
        try makeItem(id: "b2c3d4e5", title: "稍后再看视频", dir: "AI", tags: ["稍后再看"])
        try makeItem(id: "c3d4e5f6", title: "Dia 书签", dir: "AI/子目录", tags: ["书签/Develop"])
        try makeItem(id: "d4e5f6a7", title: "星标笔记", dir: "AI", tags: ["rust"], starred: true)
        try makeItem(id: "e5f6a7b8", title: "待整理笔记", tags: ["rust"])
        try makeItem(id: "f6a7b8c9", title: "公众号文章", dir: "微信文章")
        let token = try startServer()

        let (body, response) = try await send("/api/v1/sidebar", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let sidebar = try JSONDecoder().decode(RemoteReadModels.SidebarResponse.self, from: body)

        XCTAssertEqual(
            sidebar.scopes.map(\.id),
            ["all", "starred", "inbox", "wiki", "source:bilibili", "source:dia", "source:github", "weixin"],
            "顺序固定：all / starred / inbox / wiki（2026-12-01，同 Mac 侧栏），其后来源按 SourceSection.allCases，最后微信文章"
        )
        XCTAssertEqual(sidebar.scopes.map(\.title), ["全部", "星标", "待整理", "Wiki", "B 站", "Dia", "GitHub", "微信文章"])
        XCTAssertEqual(
            sidebar.scopes.map(\.count),
            [6, 1, 1, 0, 0, 0, 0, 1],
            "全部 / 星标 / 待整理 / Wiki 页数；来源目录那几行不带计数（同 Mac 侧栏）；微信文章 = 那个目录里的条数"
        )

        XCTAssertEqual(sidebar.directories.title, "目录")
        XCTAssertEqual(
            sidebar.directories.items,
            [
                RemoteReadModels.TreeNode(
                    name: "AI",
                    path: "AI",
                    count: 4,
                    children: [
                        RemoteReadModels.TreeNode(name: "子目录", path: "AI/子目录", count: 1, children: []),
                    ]
                ),
            ],
            "与 tree 端点同一形状：_inbox 不入树，count 含子目录；「微信文章」也不在这里（它钉在 scopes 里）"
        )

        XCTAssertEqual(sidebar.tags.title, "标签")
        XCTAssertEqual(
            sidebar.tags.items,
            [
                RemoteReadModels.TagCount(tag: "rust", count: 2),
                RemoteReadModels.TagCount(tag: "B站收藏夹/默认收藏夹", count: 1),
                RemoteReadModels.TagCount(tag: "书签/Develop", count: 1),
                RemoteReadModels.TagCount(tag: "稍后再看", count: 1),
            ],
            "与 Mac 侧栏同一批 topTags：count 降序，同数字典序"
        )
    }

    /// sources：每个来源都列；没同步过的那个 synced=false、没有清单，同步过的列出各页与条数
    func testSourcesResponseListsEverySource() async throws {
        let token = try startServer(saving: [.dia: diaSnapshot()])

        let (body, response) = try await send("/api/v1/sources", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let sources = try JSONDecoder().decode(RemoteReadModels.SourcesResponse.self, from: body)
        XCTAssertEqual(sources.sources.map(\.id), ["bilibili", "dia", "github"])
        XCTAssertEqual(sources.sources.map(\.title), ["B 站", "Dia", "GitHub"])
        XCTAssertEqual(sources.sources.map(\.synced), [false, true, false])
        XCTAssertEqual(sources.sources[0].shelves, [])
        XCTAssertEqual(sources.sources[2].shelves, [], "GitHub 没同步过，同样没有清单")
        XCTAssertEqual(
            sources.sources[1].shelves,
            [
                RemoteReadModels.SourceShelfSummary(id: "dia:bookmarks:Profile 1#10", title: "Develop", count: 2),
                RemoteReadModels.SourceShelfSummary(id: "dia:tabs:open", title: "打开的网址", count: 0),
            ]
        )
    }

    /// source-items：条目来自保存的列表（不是库）；每条带在不在库里、在的话给库里的编号；分页口径同条目列表
    func testSourceItemsComeFromTheSavedList() async throws {
        let url = "https://example.com/in-lib"
        let inLibrary = try library.create(WikiItem(
            id: WikiID.derive(from: URLNormalizer.key(url)), title: "库里的那一条", url: url, type: .article
        ))
        let token = try startServer(saving: [.dia: diaSnapshot()])
        let shelf = "source=dia&shelf=dia%3Abookmarks%3AProfile%201%2310"

        let (secondBody, secondResponse) = try await send("/api/v1/source-items?\(shelf)&pageSize=1&page=2", token: token)

        XCTAssertEqual(secondResponse.statusCode, 200)
        let second = try JSONDecoder().decode(RemoteReadModels.SourceItemsResponse.self, from: secondBody)
        XCTAssertEqual(second.items.map(\.title), ["不在库的"])
        XCTAssertEqual(second.items[0].sourceTag, "Dia/Develop")
        XCTAssertEqual(second.items[0].inLibrary, false)
        XCTAssertNil(second.items[0].libraryItemID)
        XCTAssertEqual(second.page.total, 2)
        XCTAssertEqual(second.page.totalPages, 2)
        XCTAssertEqual(second.page.page, 2)

        let (firstBody, _) = try await send("/api/v1/source-items?\(shelf)&pageSize=1", token: token)
        let first = try JSONDecoder().decode(RemoteReadModels.SourceItemsResponse.self, from: firstBody)
        XCTAssertEqual(first.items.first?.inLibrary, true, "库里按同一链接找得到 = 已在库")
        XCTAssertEqual(first.items.first?.libraryItemID, inLibrary.id)
        XCTAssertEqual(library.items.count, 1, "读保存的列表不给库里添任何条目")
    }

    /// 没同步过的来源、或清单不存在：404
    func testSourceItemsAreNotFoundWithoutSavedListOrShelf() async throws {
        let token = try startServer(saving: [.dia: diaSnapshot()])

        let (_, neverResponse) = try await send("/api/v1/source-items?source=bilibili&shelf=bilibili:watchlater", token: token)
        XCTAssertEqual(neverResponse.statusCode, 404, "B 站没同步过")

        let (_, missingResponse) = try await send("/api/v1/source-items?source=dia&shelf=dia:bookmarks:nope", token: token)
        XCTAssertEqual(missingResponse.statusCode, 404, "清单不存在")
    }

    /// 手机看到的与 Mac 上一致（2026-12-01）：B 站登录过期 = 登录入口、不列清单（哪怕有保存的列表）；
    /// 上次同步没做成的原因按来源各给各的
    func testSourcesCarryLoginAndSyncFailureLikeTheMac() async throws {
        let token = try startServer(
            saving: [.dia: diaSnapshot(), .bilibili: diaSnapshot()],
            states: [
                .bilibili: .init(loginRequired: true, syncFailure: "B 站未登录或登录已过期"),
                .dia: .init(loginRequired: false, syncFailure: "Dia 的书签文件读不出来"),
                // GitHub 不走登录入口：没有可用的登录是同步失败的原因（2026-12-02）
                .github: .init(loginRequired: false, syncFailure: "还没有登录 GitHub：在终端运行 gh auth login 后再同步"),
            ]
        )

        let (body, response) = try await send("/api/v1/sources", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let sources = try JSONDecoder().decode(RemoteReadModels.SourcesResponse.self, from: body)
        XCTAssertEqual(sources.sources.map(\.loginRequired), [true, false, false])
        XCTAssertEqual(sources.sources[0].shelves, [], "登录过期：Mac 换成登录入口，手机也不列清单")
        XCTAssertEqual(sources.sources[1].shelves.count, 2, "Dia 没事：保存的列表照常列")
        XCTAssertEqual(sources.sources[2].shelves, [], "GitHub 没同步过：没有清单，原因照给")
        XCTAssertEqual(
            sources.sources.map(\.syncFailure),
            ["B 站未登录或登录已过期", "Dia 的书签文件读不出来", "还没有登录 GitHub：在终端运行 gh auth login 后再同步"]
        )
    }

    /// 谁都没同步过：sources 照常 200，每个来源都是 synced=false、没有清单
    func testSourcesAreListedEvenWhenNothingWasEverSynced() async throws {
        let token = try startServer()

        let (body, response) = try await send("/api/v1/sources", token: token)

        XCTAssertEqual(response.statusCode, 200)
        let sources = try JSONDecoder().decode(RemoteReadModels.SourcesResponse.self, from: body)
        XCTAssertEqual(sources.sources.map(\.id), ["bilibili", "dia", "github"], "目录在，哪怕一条都没有")
        XCTAssertEqual(sources.sources.map(\.synced), [false, false, false])
        XCTAssertEqual(sources.sources.map(\.shelves.count), [0, 0, 0])
        XCTAssertEqual(sources.sources.map(\.loginRequired), [false, false, false])
        XCTAssertEqual(sources.sources.map(\.syncFailure), [nil, nil, nil])
    }

    /// 纯函数直测：scopes 顺序固定、0 照给、来源目录那几行不带计数；微信文章的计数照给
    func testScopeEntriesOrderAndCounts() {
        let expected = [
            RemoteReadModels.SidebarScopeEntry(id: "all", title: "全部", count: 1295),
            RemoteReadModels.SidebarScopeEntry(id: "starred", title: "星标", count: 0),
            RemoteReadModels.SidebarScopeEntry(id: "inbox", title: "待整理", count: 46),
            // Wiki 紧跟待整理，与 Mac 侧栏同序（2026-12-01：Mac 能看的手机也要能看）
            RemoteReadModels.SidebarScopeEntry(id: "wiki", title: "Wiki", count: 1),
            RemoteReadModels.SidebarScopeEntry(id: "source:bilibili", title: "B 站", count: 0),
            RemoteReadModels.SidebarScopeEntry(id: "source:dia", title: "Dia", count: 0),
            RemoteReadModels.SidebarScopeEntry(id: "source:github", title: "GitHub", count: 0),
            // 微信文章在来源目录之后（2026-12-02 用户：「和 github 同级」）
            RemoteReadModels.SidebarScopeEntry(id: "weixin", title: "微信文章", count: 0),
        ]
        XCTAssertEqual(
            RemoteReadModels.sidebarScopeEntries(totalCount: 1295, starredCount: 0, inboxCount: 46, wikiPageCount: 1),
            expected
        )
        XCTAssertEqual(
            RemoteReadModels.sidebarScopeEntries(totalCount: 1295, starredCount: 0, inboxCount: 46, wikiPageCount: 1, weixinCount: 58).last,
            RemoteReadModels.SidebarScopeEntry(id: "weixin", title: "微信文章", count: 58)
        )
    }
}

// MARK: - Wiki 页（2026-12-01：Mac 能看的手机也要能看）

extension RemoteReadBrowseFaceTests {
    func testWikiRoutes() throws {
        XCTAssertEqual(try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/wiki"), .wikiPages)
        XCTAssertEqual(
            try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/wiki/agent-%E8%AE%B0%E5%BF%86%E5%BA%93"),
            .wikiPage(slug: "agent-记忆库"),
            "中文页名经百分号编码传"
        )
        XCTAssertNil(try RemoteReadRouter.route(method: "GET", rawTarget: "/api/v1/wiki/..%2Fetc"), "页名不合法不成路")
        XCTAssertNil(try RemoteReadRouter.route(method: "POST", rawTarget: "/api/v1/wiki"), "只读")
    }

    /// 页列表 + 一页的内容：引用渲染成可点链接（与 Mac 同一个渲染），引用表标出在不在库；没有的页 404
    func testWikiPagesAndPageAreServed() async throws {
        let item = try library.create(WikiItem(id: "a1b2c3d4", title: "memorix", url: "https://example.com/m", type: .product))
        try library.writePage(slug: "memory", title: "记忆", summary: "一句话", body: "见 [[\(item.id)|memorix]] 与 [[deadbeef]]")
        let token = try startServer()

        let (listBody, listResponse) = try await send("/api/v1/wiki", token: token)
        XCTAssertEqual(listResponse.statusCode, 200)
        let list = try JSONDecoder().decode(RemoteReadModels.WikiPagesResponse.self, from: listBody)
        XCTAssertEqual(list.pages.map(\.slug), ["memory"])
        XCTAssertEqual(list.pages.first?.refCount, 2)

        let (pageBody, pageResponse) = try await send("/api/v1/wiki/memory", token: token)
        XCTAssertEqual(pageResponse.statusCode, 200)
        let page = try JSONDecoder().decode(RemoteReadModels.WikiPageResponse.self, from: pageBody)
        XCTAssertEqual(page.markdown, "见 [memorix](curator-item://a1b2c3d4) 与 ~~deadbeef~~（已不在库）")
        XCTAssertEqual(page.refs.map(\.inLibrary), [true, false])

        let (_, missing) = try await send("/api/v1/wiki/nope", token: token)
        XCTAssertEqual(missing.statusCode, 404)
    }
}
