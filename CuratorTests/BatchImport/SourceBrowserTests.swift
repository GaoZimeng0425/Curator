@testable import Curator
import XCTest

// MARK: - 来源浏览器（清单结构 / 条目按需拉 / 多选 / 收藏口径；Dia 与 B 站全程桩回放）

//
// 2026-11-28 用户改主意：侧栏「B 站」「Dia」两个目录，逐条看、多选收藏，取代「勾来源 → 整夹同步」的清单。
// 真实来源都要环境：读 Dia 的 tab 要 Dia 在运行 + 自动化授权，B 站要登录态，收条目要出网抓元数据。
// 这里三样都换成桩——Dia 两个来源经闭包回放、B 站经传输层桩、元数据经抓取桩。一个请求都不出网。
// B 站返回的形状取真实数据（2026-11-28 公开收藏夹实测；稍后再看取接口文档与 BiliSail 的读法）。

/// 书签夹具里三个清单的 id（节点 id 只在单份文件内唯一，前面冠了 profile 目录名防撞）
private let developShelfID = "dia:bookmarks:Profile 1#10"
private let mobileShelfID = "dia:bookmarks:Profile 1#root/synced"
private let openTabsShelf = SourceShelf(kind: .diaOpenTabs)
private let watchLaterShelf = SourceShelf(kind: .bilibiliWatchLater)
private let frontEndShelf = SourceShelf(kind: .bilibiliFolder(id: 100), title: "前端教程", count: 64)
private let defaultShelf = SourceShelf(kind: .bilibiliFolder(id: 101), title: "默认收藏夹", count: 3)

/// B 站传输层回放桩：按「路径 + 按键排序的查询串」回放；没登记的请求直接抛，顺带证明「多打了一次不该打的请求」。
@MainActor
private final class TransportStub: BilibiliTransport {
    var replies: [String: String] = [:]
    var requested: [String] = []

    static func key(_ path: String, _ query: [String: String]) -> String {
        path + "?" + query.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
    }

    func get(_ path: String, query: [String: String]) async throws -> Data {
        let key = Self.key(path, query)
        requested.append(key)
        guard let body = replies[key] else {
            throw BilibiliAPIError.api(code: -404, message: "桩没登记这个请求")
        }
        return Data(body.utf8)
    }

    func requests(to path: String) -> Int {
        requested.filter { $0.hasPrefix(path + "?") }.count
    }
}

/// 元数据抓取桩：回固定产物。faviconData 给 nil——落条目时 favicon 会写进真实的图标缓存目录。
@MainActor
private final class FetcherStub: MetadataFetching {
    func fetch(_ url: URL) async throws -> FetchedMetadata {
        FetchedMetadata(title: "抓到的标题", siteName: "示例站", faviconData: nil)
    }
}

/// Dia 两个来源的回放数据（引用类型：闭包里读的就是同一份，用例里随时可改）。
/// tabError 非 nil 时读 tab 抛这个错（Dia 没在运行 / 授权被拒……）。
@MainActor
private final class DiaReplay {
    var tabs: [DiaTab] = []
    var tabError: (any Error)?
    var bookmarks = DiaBookmarkLibrary(roots: [], unreadable: [])
}

@MainActor
final class SourceBrowserTests: XCTestCase {
    private var root: URL!
    private var library: WikiLibrary!
    private var replay: DiaReplay!
    private var transport: TransportStub!
    private var browser: SourceBrowser!

    /// 覆写的 setUp 继承基类的非隔离（标 @MainActor 是编译错误），而夹具属性是主线程隔离的：
    /// 所以用 async 版 setUp，建立夹具这一步回主线程做。
    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-source-browser-\(UUID().uuidString)", directoryHint: .isDirectory)
            library = WikiLibrary(root: root)
            replay = DiaReplay()
            transport = TransportStub()
            browser = makeBrowser()
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            try? FileManager.default.removeItem(at: root)
        }
        try await super.tearDown()
    }

    // MARK: 范围

    func testSourceScopeIsNotALibraryScope() {
        XCTAssertEqual(WikiQuery.Scope.source(.bilibili).title, "B 站")
        XCTAssertEqual(WikiQuery.Scope.source(.dia).title, "Dia")
        // 来源目录下列表恒为空：它的内容是来源浏览器，不是库里的条目
        let item = WikiItem(id: "a", title: "a", url: "https://example.com/a", type: .article)
        XCTAssertEqual(WikiQuery.filtered([item], scope: .source(.bilibili), query: ""), [])
        XCTAssertEqual(WikiQuery.filtered([item], scope: .source(.dia), query: "a"), [])
    }

    // MARK: Dia 的清单

    /// Dia = 各顶层收藏夹（夹里的书签含子文件夹的）+ 书签栏直属的书签 + 打开的网址；空文件夹不成清单
    func testDiaShelvesAreTopLevelFoldersThenOpenTabs() async throws {
        replay.tabs = [tab("d1", "Develop", "https://example.com/a")]
        replay.bookmarks = try bookmarks()
        await browser.load(section: .dia)

        let shelves = browser.shelves(in: .dia)
        XCTAssertEqual(shelves.map(\.title), ["Develop", "移动设备书签", "书签栏", "打开的网址"], "用户原话的次序：各个收藏夹，然后正常打开的")
        XCTAssertEqual(shelves.map(\.count), [2, 1, 1, 1], "条数含子文件夹里的书签；直属书签另成一页")
        XCTAssertEqual(shelves.map(\.id), [developShelfID, mobileShelfID, "dia:bookmarks:loose", "dia:tabs:open"])
        XCTAssertEqual(browser.diaState, .loaded)
        XCTAssertEqual(browser.unreadableBookmarks, [])

        let develop = try XCTUnwrap(shelves.first)
        let items = try XCTUnwrap(browser.load(of: develop).items)
        XCTAssertEqual(items.map(\.title), ["Git Explorer", "Cheatsheet"])
        XCTAssertEqual(items.map(\.id), ["bookmark:Profile 1#11", "bookmark:Profile 1#13"])
        XCTAssertEqual(items.map(\.sourceTag), ["书签/Develop", "书签/Develop/Quick Reference"], "书签标签记它所在的文件夹路径")
        XCTAssertEqual(items.map(\.origin), [nil, "Quick Reference"], "顶层夹名清单上已经说了，只记夹里的子文件夹")
        let first = try element(items, 0)
        XCTAssertFalse(first.isVideo, "书签是网址，不是视频")

        let loose = try XCTUnwrap(shelves.first { $0.kind == .diaLooseBookmarks })
        XCTAssertEqual(browser.load(of: loose).items?.map(\.title), ["Loose"])
        XCTAssertEqual(browser.load(of: loose).items?.first?.origin, nil, "书签栏直属的书签不在任何文件夹下")
    }

    func testEmptyBookmarkFolderIsNotAShelfAndUnreadableFilesAreReported() async throws {
        let json = Data(
            """
            {"roots": {
              "bookmark_bar": {"children": [
                {"type": "folder", "id": "10", "name": "空夹", "children": []},
                {"type": "folder", "id": "11", "name": "只有一个空子夹", "children": [
                  {"type": "folder", "id": "12", "name": "里头也是空的", "children": []}]}]},
              "other": {"children": []},
              "synced": {"children": []}}}
            """.utf8
        )
        replay.bookmarks = try DiaBookmarkLibrary(
            roots: DiaBookmarks.parse(json: json, profileKey: "Profile 1"),
            unreadable: ["Profile 2"]
        )
        await browser.load(section: .dia)

        XCTAssertEqual(browser.shelves(in: .dia).map(\.title), ["打开的网址"], "没有书签的文件夹不成清单")
        XCTAssertEqual(browser.unreadableBookmarks, ["Profile 2"], "哪份书签文件读不出来要如实报出")
    }

    /// 「打开的网址」= 开着、但不在收藏里的网址（2026-11-28 用户纠正）：与书签同一个网址的标签页不算，
    /// 同一个网址开了多个只算一次，本地文件不算；页内说明用的三个数如实。
    func testOpenTabsExcludePagesThatAreAlsoBookmarks() async throws {
        replay.tabs = [
            tab("d1", "Develop", "https://example.com/a", title: "标题 A"),
            tab("d2", "Develop", "https://example.com/cheat", title: "开着，但它就是 Develop 收藏夹里的书签"),
            tab("d3", "Work", "https://example.com/m", title: "开着，但它就是「移动设备书签」里的书签"),
            tab("d4", "Work", "https://example.com/a", title: "同一个网址又开了一个"),
            tab("d5", "Work", "file:///Users/me/local.html", title: "本地文件"),
        ]
        replay.bookmarks = try bookmarks()
        await browser.load(section: .dia)

        XCTAssertEqual(browser.openTabCounts, .init(open: 5, inBookmarks: 2, collected: 1), "两个与书签重复、一个重复网址、一个本地文件：只剩 A")
        let items = try XCTUnwrap(browser.load(of: openTabsShelf).items)
        XCTAssertEqual(items.map(\.title), ["标题 A"])
        let item = try XCTUnwrap(items.first)
        XCTAssertEqual(item.id, "tab:d1")
        XCTAssertEqual(item.sourceTag, "Dia/Develop", "来源标签记它第一次开在哪个 Space")
        XCTAssertEqual(item.origin, "Develop")
        XCTAssertFalse(browser.isInLibrary(item))
    }

    /// Dia 没在运行：只有「打开的网址」这一页读不出来，收藏夹照常（书签是直接读文件的）
    func testDiaTabsUnavailableStillListsBookmarks() async throws {
        replay.tabError = DiaTabReaderError.notRunning
        replay.bookmarks = try bookmarks()
        await browser.load(section: .dia)

        XCTAssertEqual(browser.diaState, .unavailable("Dia 没在运行——打开 Dia 后再刷新"))
        XCTAssertEqual(browser.load(of: openTabsShelf), .failed("Dia 没在运行——打开 Dia 后再刷新"))
        XCTAssertEqual(browser.shelves(in: .dia).map(\.title), ["Develop", "移动设备书签", "书签栏", "打开的网址"])
        XCTAssertEqual(browser.load(of: SourceShelf(kind: .diaBookmarks(folderID: "Profile 1#10"))).items?.count, 2)
        XCTAssertEqual(browser.shelves(in: .dia).last?.count, nil, "没读到标签页就没有条数")
    }

    // MARK: B 站的清单与登录态

    func testBilibiliShelvesFollowLoginState() async {
        XCTAssertTrue(browser.shelves(in: .bilibili).isEmpty, "还没查过登录态：不列清单")
        XCTAssertEqual(browser.load(of: watchLaterShelf), .idle)

        // nav 对未登录也回 code=0，只是 isLogin=false
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":0,"data":{"isLogin":false}}"#
        await browser.load(section: .bilibili)
        XCTAssertEqual(browser.bilibiliState, .loggedOut, "未登录单列，界面据此出登录入口")
        XCTAssertTrue(browser.shelves(in: .bilibili).isEmpty)

        // 登录过期时 nav 直接回 -101：同样记成未登录，不是「失败」
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":-101,"message":"账号未登录","data":null}"#
        await browser.load(section: .bilibili, force: true)
        XCTAssertEqual(browser.bilibiliState, .loggedOut)

        // 风控不是未登录：记成 failed，原因原样带出
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":-352,"message":"风控校验失败","data":null}"#
        await browser.load(section: .bilibili, force: true)
        XCTAssertEqual(browser.bilibiliState, .failed("B 站风控拦截（风控校验失败）——稍等几分钟再试"))
        XCTAssertTrue(browser.shelves(in: .bilibili).isEmpty, "拉不到收藏夹就不列")

        stubSignedIn()
        let rechecked = await browser.recheckBilibiliLogin()
        XCTAssertTrue(rechecked)
        XCTAssertEqual(browser.bilibiliState, .loggedIn("测试用户"))
        let shelves = browser.shelves(in: .bilibili)
        XCTAssertEqual(shelves.map(\.title), ["前端教程", "默认收藏夹", "稍后再看"], "用户原话的次序：各收藏夹，然后稍后再看；空标题的默认夹给一个说得出口的名字")
        XCTAssertEqual(shelves.map(\.count), [64, 3, nil], "收藏夹自带条数；稍后再看的条数要拉过才知道")
        XCTAssertEqual(browser.activeShelf(in: .bilibili), frontEndShelf, "没选过 = 第一个")
    }

    /// B 站的条目点到哪页拉哪页，拉过进缓存不重拉；稍后再看拉完条数补到清单上
    func testBilibiliShelfItemsLoadOnDemandAndAreCached() async throws {
        stubSignedIn()
        stubFolder()
        stubWatchLater([video("BV1GJ411x7h7", title: "视频一"), video("BV1GJ411x7h8", title: "视频二")])
        await browser.load(section: .bilibili)
        XCTAssertEqual(transport.requests(to: BilibiliClient.folderVideosPath), 0, "进目录只查登录态与收藏夹清单，不拉夹内视频")

        browser.loadItemsIfNeeded(frontEndShelf)
        XCTAssertEqual(browser.load(of: frontEndShelf), .loading, "发起后立刻是加载态，不赌 Task 什么时候起跑")
        await waitUntil { self.browser.load(of: frontEndShelf).items != nil }
        let item = try XCTUnwrap(browser.load(of: frontEndShelf).items?.first)
        XCTAssertEqual(item.id, "bilibili:BV1xx411c7mD")
        XCTAssertEqual(item.title, "夹内视频")
        XCTAssertEqual(item.url, "https://www.bilibili.com/video/BV1xx411c7mD", "条目链接落 canonical 视频页")
        XCTAssertTrue(item.isVideo)
        XCTAssertEqual(item.author, "某 UP 主")
        XCTAssertEqual(item.summary, "视频简介")
        XCTAssertEqual(item.cover, "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg")
        XCTAssertEqual(item.durationLabel, "10:30")
        XCTAssertEqual(item.sourceTag, "B站收藏夹/前端教程")

        browser.loadItemsIfNeeded(frontEndShelf)
        browser.loadItemsIfNeeded(frontEndShelf)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.requests(to: BilibiliClient.folderVideosPath), 1, "拉过就进缓存，不重拉")

        browser.loadItemsIfNeeded(watchLaterShelf)
        await waitUntil { self.browser.watchLaterCount != nil }
        XCTAssertEqual(browser.watchLaterCount, 2)
        XCTAssertEqual(browser.shelves(in: .bilibili).last?.count, 2, "拉完条数补到清单上")
        XCTAssertEqual(browser.load(of: watchLaterShelf).items?.map(\.sourceTag), ["稍后再看", "稍后再看"])

        // 没登记的夹：这一页记成失败，带接口码；别的页不受影响
        browser.loadItemsIfNeeded(defaultShelf)
        await waitUntil { self.browser.shelfLoads[defaultShelf.id] != .loading }
        XCTAssertEqual(browser.load(of: defaultShelf), .failed("B 站接口返回错误 -404：桩没登记这个请求"))
        XCTAssertEqual(browser.load(of: frontEndShelf).items?.count, 1)
    }

    // MARK: 多选

    func testSelectingPickAllAndSwitchingShelf() async throws {
        stubSignedIn()
        stubWatchLater([video("BV1GJ411x7h7", title: "一"), video("BV1GJ411x7h8", title: "二"), video("BV1GJ411x7h9", title: "三")])
        await browser.load(section: .bilibili)
        browser.selectShelf(watchLaterShelf)
        XCTAssertEqual(browser.activeShelf(in: .bilibili), watchLaterShelf)
        browser.loadItemsIfNeeded(watchLaterShelf)
        await waitUntil { self.browser.load(of: watchLaterShelf).items?.count == 3 }
        let items = browser.items(in: watchLaterShelf)
        XCTAssertFalse(browser.areAllPicked(in: items), "一条没勾不算全选")

        browser.isSelecting = true
        let first = try element(items, 0)
        browser.togglePicked(first)
        XCTAssertEqual(browser.selectedItemIDs, [first.id])
        XCTAssertEqual(browser.pickedItems(in: items).map(\.title), ["一"])
        browser.pickAll(in: items)
        XCTAssertEqual(browser.selectedItemIDs, Set(items.map(\.id)), "全选 = 这一页的每一条")
        XCTAssertTrue(browser.areAllPicked(in: items))
        browser.pickAll(in: items)
        XCTAssertTrue(browser.selectedItemIDs.isEmpty, "已经全选了再点一次 = 全部取消")

        // 退出多选（右上角「完成」/ 胶囊「取消」）：勾的都清掉
        browser.isSelecting = true
        try browser.togglePicked(element(items, 1))
        browser.isSelecting = false
        XCTAssertTrue(browser.selectedItemIDs.isEmpty)

        // 进多选时详情收起（详情是浮在网格上的浮层，多选时网格要整幅可用）
        browser.isSelecting = false
        try browser.select(element(items, 1))
        XCTAssertNotNil(browser.selectedItem)
        browser.isSelecting = true
        XCTAssertNil(browser.selectedItem, "进多选时收起详情")
        browser.isSelecting = false

        // 换一页：多选与详情都不带过去
        browser.isSelecting = true
        try browser.togglePicked(element(items, 2))
        try browser.select(element(items, 0))
        XCTAssertNotNil(browser.selectedItem)
        browser.selectShelf(frontEndShelf)
        XCTAssertFalse(browser.isSelecting)
        XCTAssertTrue(browser.selectedItemIDs.isEmpty)
        XCTAssertNil(browser.selectedItem)
        XCTAssertEqual(browser.activeShelf(in: .bilibili), frontEndShelf)
    }

    // MARK: 收藏

    /// 「打开的网址」全选后收：只收该收的那几条、同一条链接只收一次、都在「待整理」、来源 .sync、tags 是来源标签；
    /// 库里已有的那一条如实计成「已在库」；同一批再收一次一条不新增。
    /// 与书签同一个网址的标签页（Dup，书签里是 Cheatsheet 的第三种写法）不在这一页上，经收藏夹那一页收。
    func testCollectOpenTabsOnceIntoInbox() async throws {
        let existingURL = "https://example.com/existing"
        let existing = try library.create(WikiItem(
            id: WikiID.derive(from: URLNormalizer.key(existingURL)), title: "库里已有的", url: existingURL, type: .article
        ))
        replay.tabs = [
            tab("d1", "Develop", "https://example.com/a", title: "标题 A"),
            tab("d2", "Develop", "https://example.com/dup", title: "标题 Dup"),
            tab("d3", "Develop", "https://www.example.com/dup/", title: "同一链接的另一种写法"),
            tab("d4", "Develop", existingURL, title: "库里已有"),
            tab("d5", "Develop", "file:///Users/me/local.html", title: "本地文件"),
            tab("d6", "Develop", "dia://start", title: "浏览器内部页"),
        ]
        replay.bookmarks = try bookmarks()
        await browser.load(section: .dia)
        browser.selectShelf(openTabsShelf)
        let items = browser.items(in: openTabsShelf)
        XCTAssertEqual(items.map(\.title), ["标题 A", "库里已有"], "与书签重复的网址、重复网址、本地文件、浏览器内部页都不在页面上")
        XCTAssertTrue(try browser.isInLibrary(element(items, 1)), "库里已有的那一条，卡片上标「已在库」")
        XCTAssertFalse(try browser.isInLibrary(element(items, 0)))

        browser.isSelecting = true
        browser.pickAll(in: items)
        browser.collect(browser.pickedItems(in: items))
        XCTAssertEqual(browser.isCollecting, true, "发起后立刻是收藏中")
        await waitUntil { self.browser.runner.phase == .finished }
        XCTAssertEqual(browser.runner.phase, .finished, "收藏应在超时前跑完")
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1, existing: 1), "新收 A 一条；库里原有的那条计成已在库")
        XCTAssertFalse(browser.isCollecting)
        XCTAssertFalse(browser.isSelecting, "收完退出多选")
        XCTAssertTrue(browser.selectedItemIDs.isEmpty)
        XCTAssertEqual(browser.reportToken, 1)
        XCTAssertEqual(library.items.count, 2, "只收该收的一条；库里原有的那条不动")
        let first = try element(items, 0)
        XCTAssertTrue(browser.isInLibrary(first), "收完卡片上的「已在库」跟着变")
        let collected = try XCTUnwrap(browser.libraryItem(for: first))
        XCTAssertEqual(collected.title, "标题 A")

        for item in library.items where item.id != existing.id {
            XCTAssertTrue(item.path.hasPrefix("_inbox/"), "收进来的都在「待整理」")
            XCTAssertEqual(item.source, .sync)
            XCTAssertEqual(item.body, "", "只收元数据，正文留给之后")
        }
        XCTAssertEqual(collected.title, "标题 A", "页面自带的标题显式传入，比抓取的新鲜")
        XCTAssertEqual(collected.tags, ["Dia/Develop"])
        XCTAssertEqual(collected.site, "示例站")
        XCTAssertNil(library.items.first { $0.url?.hasPrefix("file:") == true }, "本地文件不成条目")
        let kept = try XCTUnwrap(library.item(id: existing.id))
        XCTAssertEqual(kept.title, "库里已有的", "已在库的不动")
        XCTAssertEqual(kept.source, .manual)

        // 同一批再收一次：两条都已在库，一条不新增，也不起跑队列
        browser.collect(items)
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(existing: 2))
        XCTAssertEqual(browser.reportToken, 2)
        XCTAssertEqual(library.items.count, 2)
        XCTAssertEqual(browser.runner.phase, .finished, "全是已在库时直接出结果，队列不起跑")
    }

    /// 收藏夹里的书签：整页全选，标签按书签所在的文件夹路径记；子文件夹里的书签也经这一页收
    func testCollectBookmarkShelfItems() async throws {
        replay.bookmarks = try bookmarks()
        await browser.load(section: .dia)
        let develop = try XCTUnwrap(browser.shelves(in: .dia).first)
        let items = browser.items(in: develop)
        browser.isSelecting = true
        browser.pickAll(in: items)
        browser.collect(browser.pickedItems(in: items))
        await waitUntil { self.browser.runner.phase == .finished }

        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 2))
        XCTAssertEqual(library.items.count, 2)
        let gitExplorer = try element(items, 0)
        let cheat = try XCTUnwrap(browser.libraryItem(for: gitExplorer))
        XCTAssertEqual(cheat.title, "Git Explorer")
        XCTAssertEqual(cheat.tags, ["书签/Develop"], "书签按文件夹路径记")
        XCTAssertEqual(cheat.source, .sync)
        let cheatsheetBookmark = try element(items, 1)
        let cheatsheet = try XCTUnwrap(browser.libraryItem(for: cheatsheetBookmark))
        XCTAssertEqual(cheatsheet.title, "Cheatsheet")
        XCTAssertEqual(cheatsheet.tags, ["书签/Develop/Quick Reference"])
    }

    func testCollectWatchLaterAndFavoriteFolderVideos() async throws {
        stubSignedIn()
        stubFolder()
        stubWatchLater([video("BV1GJ411x7h7", title: "视频标题")])
        await browser.load(section: .bilibili)
        browser.loadItemsIfNeeded(watchLaterShelf)
        await waitUntil { self.browser.load(of: watchLaterShelf).items?.count == 1 }
        let later = browser.items(in: watchLaterShelf)
        browser.collect(later)
        await waitUntil { self.browser.runner.phase == .finished }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        let firstLater = try element(later, 0)
        let item = try XCTUnwrap(browser.libraryItem(for: firstLater))
        XCTAssertEqual(item.url, "https://www.bilibili.com/video/BV1GJ411x7h7", "条目链接落 canonical 视频页")
        XCTAssertEqual(item.tags, ["稍后再看"])
        XCTAssertEqual(item.type, .videoLink)
        XCTAssertEqual(item.title, "视频标题")
        XCTAssertEqual(item.cover, "https://i0.hdslb.com/bfs/archive/BV1GJ411x7h7.jpg", "列表接口自带的封面直接带上")
        XCTAssertEqual(item.source, .sync)

        browser.loadItemsIfNeeded(frontEndShelf)
        await waitUntil { self.browser.load(of: frontEndShelf).items != nil }
        let favorites = browser.items(in: frontEndShelf)
        browser.collect(favorites)
        await waitUntil { self.browser.reportToken == 2 }
        XCTAssertEqual(browser.runner.phase, .finished, "收藏应在超时前跑完")
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        let firstFavorite = try element(favorites, 0)
        XCTAssertEqual(browser.libraryItem(for: firstFavorite)?.tags, ["B站收藏夹/前端教程"], "收藏夹的视频按夹名记")
        XCTAssertEqual(browser.libraryItem(for: firstFavorite)?.type, .videoLink)
    }

    func testCollectedTypesFollowTheLibraryConvention() async {
        // 库里存量：GitHub 仓库 / Product Hunt 产品页是「产品」，普通网页是「文章」
        replay.tabs = [
            tab("d1", "Develop", "https://github.com/apple/swift-argument-parser"),
            tab("d2", "Develop", "https://www.producthunt.com/products/linear"),
            tab("d3", "Develop", "https://example.com/post/how-to"),
        ]
        await browser.load(section: .dia)
        browser.selectShelf(openTabsShelf)
        let items = browser.items(in: openTabsShelf)
        browser.collect(items)
        await waitUntil { self.browser.runner.phase == .finished }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 3))
        for source in items {
            let expected: ItemType = source.url.hasPrefix("https://example.com") ? .article : .product
            XCTAssertEqual(browser.libraryItem(for: source)?.type, expected, source.url)
        }
    }

    /// 详情里的「在资料库中查看」：回到「全部」并选中那一条
    func testRevealInLibrarySelectsTheItemUnderAll() async throws {
        let url = "https://example.com/a"
        let item = try library.create(WikiItem(id: WikiID.derive(from: URLNormalizer.key(url)), title: "A", url: url, type: .article))
        replay.tabs = [tab("d1", "Develop", url, title: "A")]
        await browser.load(section: .dia)
        browser.selectShelf(openTabsShelf)
        let source = try XCTUnwrap(browser.items(in: openTabsShelf).first)
        library.scope = .source(.dia)
        library.query = "搜不到它的词"
        browser.select(source)
        browser.isSelecting = true

        browser.revealInLibrary(source)
        XCTAssertEqual(library.scope, .all)
        XCTAssertEqual(library.query, "", "被搜索词挡住时先清搜索")
        XCTAssertEqual(library.selectedID, item.id)
        XCTAssertNil(browser.selectedItem)
        XCTAssertFalse(browser.isSelecting)
    }

    func testRefreshDropsCachedBilibiliItems() async {
        stubSignedIn()
        stubFolder()
        await browser.load(section: .bilibili)
        browser.loadItemsIfNeeded(frontEndShelf)
        await waitUntil { self.browser.load(of: frontEndShelf).items != nil }
        XCTAssertEqual(transport.requests(to: BilibiliClient.folderVideosPath), 1)

        await browser.refresh(section: .bilibili)
        XCTAssertEqual(browser.load(of: frontEndShelf), .loading, "刷新：已拉的条目丢掉，当前页重拉")
        await waitUntil { self.browser.load(of: frontEndShelf).items != nil }
        XCTAssertEqual(transport.requests(to: BilibiliClient.folderVideosPath), 2, "当前页重新拉")
        XCTAssertEqual(browser.shelves(in: .bilibili).first, frontEndShelf)
    }
}

// MARK: - 布景与辅助

extension SourceBrowserTests {
    /// 建来源浏览器：Dia 两个来源走回放、B 站走传输层桩、收录服务用抓取桩且来源记 .sync（闭包只抓回放数据）。
    private func makeBrowser() -> SourceBrowser {
        let dia: DiaReplay = replay
        let stub: TransportStub = transport
        return SourceBrowser(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: FetcherStub(), defaultSource: .sync),
            bilibiliTransport: stub,
            // 会话用临时目录里的凭证文件：测试绝不碰真实登录态
            bilibiliSession: BilibiliSession(store: BilibiliCredentialStore(baseURL: root)),
            readDiaTabs: {
                if let error = dia.tabError {
                    throw error
                }
                return dia.tabs
            },
            loadBookmarks: { dia.bookmarks }
        )
    }

    private func tab(_ id: String, _ profile: String, _ url: String, title: String? = nil) -> DiaTab {
        DiaTab(id: id, profile: profile, title: title ?? "标题 \(id)", url: url, isPinned: false)
    }

    /// 书签夹具：Develop 夹（内含 Quick Reference 子夹）+ 顶层直属书签 Loose + 有一条的「移动设备书签」。
    /// Cheatsheet 的地址与收藏布景里 tab 的 Dup 是同一条链接的第三种写法（http、大写路径）。
    private func bookmarks() throws -> DiaBookmarkLibrary {
        let json = Data(
            """
            {"roots": {
              "bookmark_bar": {"children": [
                {"type": "folder", "id": "10", "name": "Develop", "children": [
                  {"type": "url", "id": "11", "name": "Git Explorer", "url": "https://example.com/cheat"},
                  {"type": "folder", "id": "12", "name": "Quick Reference", "children": [
                    {"type": "url", "id": "13", "name": "Cheatsheet", "url": "http://example.com/DUP"}]}]},
                {"type": "url", "id": "20", "name": "Loose", "url": "https://example.com/loose"}]},
              "other": {"children": []},
              "synced": {"children": [{"type": "url", "id": "30", "name": "Mobile one", "url": "https://example.com/m"}]}}}
            """.utf8
        )
        let roots = try DiaBookmarks.parse(json: json, profileKey: "Profile 1")
        return DiaBookmarkLibrary(roots: roots, unreadable: [])
    }

    /// 登记「已登录（mid 42）+ 两个收藏夹」
    private func stubSignedIn() {
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] =
            #"{"code":0,"message":"0","data":{"isLogin":true,"mid":42,"uname":"测试用户"}}"#
        transport.replies[TransportStub.key(BilibiliClient.folderListPath, ["up_mid": "42"])] =
            #"{"code":0,"data":{"count":2,"list":[{"id":100,"title":"前端教程","media_count":64},{"id":101,"title":"","media_count":3}]}}"#
    }

    /// 登记「前端教程」收藏夹的第 1 页（一条）。形状照真实返回（2026-11-28 公开收藏夹实测）：
    /// 列表键是 medias，条目用 upper / intro / cover
    private func stubFolder() {
        let query = ["media_id": "100", "pn": "1", "ps": "20", "keyword": "", "order": "mtime", "type": "0", "tid": "0", "platform": "web"]
        let video = """
        {"id": 1, "type": 2, "title": "夹内视频", "cover": "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg", "intro": "视频简介", "duration": 630, "upper": {"mid": 7, "name": "某 UP 主"}, "bvid": "BV1xx411c7mD"}
        """
        transport.replies[TransportStub.key(BilibiliClient.folderVideosPath, query)] =
            #"{"code":0,"message":"OK","data":{"info":{"id":100,"media_count":1},"medias":[\#(video.trimmingCharacters(in: .whitespacesAndNewlines))],"has_more":false,"ttl":1}}"#
    }

    /// 登记「稍后再看」：一次给完、不分页（BiliSail 与接口文档同），空时 list 为 null
    private func stubWatchLater(_ videos: [String]) {
        let list = videos.isEmpty ? "null" : "[" + videos.joined(separator: ",") + "]"
        transport.replies[TransportStub.key(BilibiliClient.watchLaterPath, [:])] =
            #"{"code":0,"data":{"count":\#(videos.count),"list":\#(list)}}"#
    }

    /// 一条视频 JSON（键名同稍后再看接口：owner / desc；封面给协议相对地址）
    private func video(_ bvid: String, title: String) -> String {
        """
        {"aid": 1, "bvid": "\(bvid)", "title": "\(title)", "pic": "http://i0.hdslb.com/bfs/archive/\(bvid).jpg", "duration": 630, "desc": "视频简介", "owner": {"mid": 7, "name": "某 UP 主"}}
        """
    }

    /// 第 n 条；不够数时报失败并抛出——直接下标越界会崩掉整个测试进程，后面的用例全成「没跑」
    /// 叫 element 不叫 item：测试里满地都是 `let item = …`，同名会被局部变量遮蔽（2026-11-28 实录）
    private func element(_ items: [SourceItem], _ index: Int, file: StaticString = #filePath, line: UInt = #line) throws -> SourceItem {
        guard index < items.count else {
            XCTFail("没有第 \(index) 条（共 \(items.count) 条）", file: file, line: line)
            throw IndexError.outOfRange
        }
        return items[index]
    }

    private enum IndexError: Error {
        case outOfRange
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
