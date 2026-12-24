@testable import Curator
import XCTest

// MARK: - 来源浏览器（保存的列表 / 同步 / 多选 / 收藏；Dia、B 站、GitHub 全程桩回放）

//
// 2026-11-28 用户改主意：侧栏「B 站」「Dia」两个目录，逐条看、多选收藏，取代「勾来源 → 整夹同步」的清单。
// 2026-11-29 用户纠正（原话）：「我点同步, 是把列表同步成最新的, 不是进收藏, 同步和现在的刷新是同一个功能. 应该删除一个.
// 同步以后, 把最新列表落库, 不是进收藏, 这样我在手机上也能看, 有列表就够了!」「收藏需要我自己一个一个点击!」
// 所以这里钉两件事：① 同步只把清单与条目存成快照，库里一条不多；② 收藏是用户自己点的动作，照旧进「待整理」。
// 真实来源都要环境：读 Dia 的 tab 要 Dia 在运行 + 自动化授权，B 站要登录态，GitHub 要本机的 gh 登录，收条目要出网抓元数据。
// 这里都换成桩——Dia 两个来源经闭包回放、B 站与 GitHub 经传输层桩（GitHub 的令牌也不问真实的 gh）、元数据经抓取桩。一个请求都不出网。
// B 站返回的形状取真实数据（2026-11-28 公开收藏夹实测；稍后再看取接口文档与 BiliSail 的读法）；GitHub 的样本见 GitHubStarsClientTests。

/// 书签夹具里 Develop 这一页的清单 id（节点 id 只在单份文件内唯一，前面冠了 profile 目录名防撞）
private let developShelfID = "dia:bookmarks:Profile 1#10"
private let openTabsShelf = SourceShelf(kind: .diaOpenTabs)
private let watchLaterShelf = SourceShelf(kind: .bilibiliWatchLater)
private let frontEndShelf = SourceShelf(kind: .bilibiliFolder(id: 100))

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
/// timingOutHosts 里的主机抓取超时（断网 / 站点挂了 / 被风控），goneHosts 里的回 404（链接已死）；
/// delay 让每次抓取慢一点，好在收藏进行中插进别的操作。
@MainActor
private final class FetcherStub: MetadataFetching {
    var timingOutHosts: Set<String> = []
    var goneHosts: Set<String> = []
    var delay: Duration = .zero

    func fetch(_ url: URL) async throws -> FetchedMetadata {
        if delay > .zero {
            // 任务已被取消 = 请求被取消（真实的 URLSession 如此）：在这一步抛取消
            try await Task.sleep(for: delay)
        }
        let host = url.host ?? ""
        if goneHosts.contains(host) {
            throw MetadataFetchError.httpStatus(404)
        }
        if timingOutHosts.contains(host) {
            throw URLError(.timedOut)
        }
        return FetchedMetadata(title: "抓到的标题", siteName: "示例站", faviconData: nil)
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

/// GitHub 的回放数据（引用类型，同上）：error 非 nil = 取令牌就失败（没装 gh / 没登录）；
/// 接口返回由 GitHubTransportStub 按游标回放（样本见 GitHubStarsClientTests）
@MainActor
private final class GitHubReplay {
    var token = "stub-token"
    var error: (any Error)?
}

@MainActor
final class SourceBrowserTests: XCTestCase {
    private var root: URL!
    private var library: WikiLibrary!
    private var store: SourceSnapshotStore!
    private var replay: DiaReplay!
    private var transport: TransportStub!
    private var fetcher: FetcherStub!
    private var githubTransport: GitHubTransportStub!
    private var github: GitHubReplay!
    private var browser: SourceBrowser!

    /// 覆写的 setUp 继承基类的非隔离（标 @MainActor 是编译错误），而夹具属性是主线程隔离的：
    /// 所以用 async 版 setUp，建立夹具这一步回主线程做。
    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-source-browser-\(UUID().uuidString)", directoryHint: .isDirectory)
            library = WikiLibrary(root: root)
            store = SourceSnapshotStore(library: library)
            replay = DiaReplay()
            transport = TransportStub()
            fetcher = FetcherStub()
            githubTransport = GitHubTransportStub()
            github = GitHubReplay()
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
        XCTAssertEqual(WikiQuery.Scope.source(.github).title, "GitHub")
        XCTAssertEqual(SourceSection.allCases, [.bilibili, .dia, .github], "次序即侧栏次序（B 站、Dia 之后是 GitHub）")
        // 来源目录下列表恒为空：它的内容是来源浏览器，不是库里的条目
        let entry = WikiItem(id: "a", title: "a", url: "https://example.com/a", type: .article)
        XCTAssertEqual(WikiQuery.filtered([entry], scope: .source(.bilibili), query: ""), [])
        XCTAssertEqual(WikiQuery.filtered([entry], scope: .source(.dia), query: "a"), [])
        XCTAssertEqual(WikiQuery.filtered([entry], scope: .source(.github), query: ""), [])
    }

    // MARK: GitHub（星标）

    /// stars-page-1 末尾给的真实游标
    private let githubPageOneCursor = "Y3Vyc29yOnYyOpK5MjAyNS0xMi0yMVQxMToyMTozNSswODowMM4mZyax"

    /// 清单与来源标签的名字是固定的
    func testGitHubShelfIsNamedStars() {
        let shelf = SourceShelf(kind: .githubStars)
        XCTAssertEqual(shelf.id, "github:stars")
        XCTAssertEqual(shelf.title, "星标")
        XCTAssertEqual(shelf.section, .github)
    }

    /// 同步 GitHub：全部星标成一页「星标」，最近星标的在前；只保存列表，库里一条不多
    func testSyncGitHubSavesStarsAndCollectsNothing() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-1"))
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"), forCursor: githubPageOneCursor)

        await browser.sync(section: .github)

        XCTAssertNil(browser.syncFailure(in: .github))
        XCTAssertEqual(browser.lastSyncOutcome(in: .github), .synced)
        let shelves = browser.shelves(in: .github)
        XCTAssertEqual(shelves.map(\.title), ["星标"])
        XCTAssertEqual(shelves.map(\.count), [11], "条数是实际拉到的（两页接起来）")
        XCTAssertEqual(githubTransport.requestedCursors, [nil, githubPageOneCursor], "按游标翻到没有下一页")
        let stars = browser.items(in: shelves.first)
        XCTAssertEqual(Array(stars.map(\.title).prefix(3)), ["stablebox/StableBar", "volcengine/OpenViking", "CopilotKit/OpenBot"])
        let first = try element(stars, 0)
        XCTAssertEqual(first.id, "github:stablebox/stablebar", "id 用小写全名，带来源前缀")
        XCTAssertEqual(first.title, "stablebox/StableBar", "标题是 账号/仓库名")
        XCTAssertEqual(first.url, "https://github.com/stablebox/StableBar")
        XCTAssertEqual(first.sourceTag, "GitHub 星标")
        XCTAssertEqual(first.author, "stablebox", "卡片脚行是所属账号")
        XCTAssertEqual(first.origin, "★ \(365.formatted()) · Swift", "卡片第三行是星数与主语言")
        XCTAssertEqual(first.cover, "https://repository-images.githubusercontent.com/1420501280/a4295a70-c60c-4d45-9512-bea4fbd8913d", "封面是仓库预览图")
        XCTAssertFalse(first.isVideo)
        XCTAssertEqual(browser.statusLine(in: .github), "", "有清单可列，tab 条位置上不出说明字")
        XCTAssertTrue(library.items.isEmpty, "同步不收任何东西")
        XCTAssertEqual(browser.runner.phase, .idle, "同步不起收藏的队列")
        let saved = try XCTUnwrap(store.load(.github))
        XCTAssertEqual(saved.itemCount, 11, "列表落了盘")
        let remote = browser.remoteSyncState(for: .github)
        XCTAssertFalse(remote.loginRequired)
        XCTAssertNil(remote.syncFailure)
    }

    /// 没有可用的 GitHub 登录（没装 gh / 没登录 / 过期）：记成这个目录的同步失败，原因带下一步该做什么，
    /// 一页都不请求；手机上说的与 Mac 一致
    func testGitHubWithoutLoginIsReportedAsSyncFailure() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"))
        github.error = GitHubStarsError.notLoggedIn("还没有登录 GitHub：在终端运行 gh auth login 后再同步")

        await browser.sync(section: .github)

        XCTAssertEqual(browser.syncFailure(in: .github), "还没有登录 GitHub：在终端运行 gh auth login 后再同步")
        XCTAssertTrue(githubTransport.requestedCursors.isEmpty, "没登录就不出网")
        XCTAssertFalse(browser.hasSnapshot(.github))
        XCTAssertTrue(browser.shelves(in: .github).isEmpty)
        XCTAssertEqual(browser.statusLine(in: .github), "GitHub 读不出来")
        XCTAssertEqual(browser.remoteSyncState(for: .github).syncFailure, "还没有登录 GitHub：在终端运行 gh auth login 后再同步")
        XCTAssertFalse(browser.remoteSyncState(for: .github).loginRequired, "「没登录」走同步失败的原因说，不是 B 站那种登录入口")
        XCTAssertNil(browser.syncFailure(in: .dia), "GitHub 的失败不出在别的目录下")
    }

    /// 先同步成功、后来没做成（限流）：旧列表照常可看，原因留着
    func testGitHubKeepsTheSavedListWhenALaterSyncFails() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"))
        await browser.sync(section: .github)
        github.error = GitHubStarsError.rateLimited("limit")

        await browser.sync(section: .github)

        XCTAssertEqual(browser.shelves(in: .github).map(\.count), [8], "旧列表照常可看")
        XCTAssertEqual(browser.syncFailure(in: .github), "GitHub 限流了（limit）——过一会儿再同步")
    }

    /// 一个星标都没有：算同步过（整栏说明据此说「还没有星标」而不是「还没有同步过」），但没有清单
    func testGitHubWithNoStarsSavesAnEmptyList() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-empty"))

        await browser.sync(section: .github)

        XCTAssertNil(browser.syncFailure(in: .github))
        XCTAssertTrue(browser.hasSnapshot(.github))
        XCTAssertTrue(browser.shelves(in: .github).isEmpty)
        XCTAssertEqual(browser.statusLine(in: .github), "")
    }

    /// 收藏一个星标仓库是用户自己点的动作：进库、来源标签是「GitHub 星标」，收完卡片上标「已在库」
    func testCollectStarredRepository() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"))
        await browser.sync(section: .github)
        let stars = browser.items(in: browser.shelves(in: .github).first)
        let repo = try element(stars, 0)
        XCTAssertFalse(browser.isInLibrary(repo))

        browser.collect([repo])
        await waitUntil { self.browser.runner.phase == .finished }

        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        let collected = try XCTUnwrap(browser.libraryItem(for: repo))
        XCTAssertEqual(collected.title, "ustbhuangyi/better-scroll", "清单自带的标题（账号/仓库名）")
        XCTAssertEqual(collected.tags, ["GitHub 星标"])
        XCTAssertEqual(collected.source, .sync)
        XCTAssertTrue(browser.isInLibrary(repo), "收完卡片上标「已在库」")
    }

    func testStarsLineShowsCountAndLanguage() {
        XCTAssertEqual(SourceItem.starsLine(count: 365, language: "Swift"), "★ \(365.formatted()) · Swift")
        XCTAssertEqual(SourceItem.starsLine(count: 1, language: nil), "★ \(1.formatted())", "没有主语言就只有星数")
        XCTAssertEqual(SourceItem.starsLine(count: 1, language: ""), "★ \(1.formatted())")
    }

    /// 来源目录的搜索只筛网格里显示的条目：查标题 / 简介 / 作者 / 链接 / 第三行，多词 AND、不分大小写；保存的列表不动
    func testSearchFiltersWhatTheGridShows() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-1"))
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"), forCursor: githubPageOneCursor)
        await browser.sync(section: .github)
        let shelf = browser.shelves(in: .github).first
        XCTAssertEqual(browser.visibleItems(in: shelf).count, 11, "没有搜索词 = 全部")

        browser.query = "swift"
        XCTAssertEqual(browser.visibleItems(in: shelf).map(\.title), ["stablebox/StableBar"], "第三行的主语言也搜得到")
        XCTAssertEqual(browser.items(in: shelf).count, 11, "保存的列表不动")

        browser.query = "better iscroll"
        XCTAssertEqual(browser.visibleItems(in: shelf).map(\.title), ["ustbhuangyi/better-scroll"], "多词 AND：一个在标题、一个在简介")

        browser.query = "OPENVIKING"
        XCTAssertEqual(browser.visibleItems(in: shelf).map(\.title), ["volcengine/OpenViking"], "不分大小写")

        browser.query = "没有这个词"
        XCTAssertTrue(browser.visibleItems(in: shelf).isEmpty)

        browser.query = "   "
        XCTAssertEqual(browser.visibleItems(in: shelf).count, 11, "只有空白 = 没有搜索词")
    }

    /// 「全选 / 收藏」只对筛出来的条目生效
    func testPickAllOnlyPicksWhatTheSearchLeft() async throws {
        try githubTransport.register(GitHubStarsFixtures.data("stars-page-last"))
        await browser.sync(section: .github)
        let shelf = browser.shelves(in: .github).first
        browser.query = "vue"

        let visible = browser.visibleItems(in: shelf)
        XCTAssertEqual(visible.map(\.title), ["vuetifyjs/vuetify", "vuejs/vue"])
        browser.isSelecting = true
        browser.pickAll(in: visible)

        XCTAssertTrue(browser.areAllPicked(in: visible))
        XCTAssertEqual(browser.pickedItems(in: browser.items(in: shelf)).count, 2, "没筛出来的不被勾上")
    }

    // MARK: 没同步过

    /// 进目录读的是保存的列表：没同步过就什么都没有，也不联网
    func testNothingToShowBeforeTheFirstSync() {
        browser.load(section: .dia)
        browser.load(section: .bilibili)

        XCTAssertTrue(browser.shelves(in: .dia).isEmpty)
        XCTAssertTrue(browser.shelves(in: .bilibili).isEmpty)
        XCTAssertFalse(browser.hasSnapshot(.dia))
        XCTAssertFalse(browser.hasSnapshot(.bilibili))
        XCTAssertEqual(browser.bilibiliState, .neverSynced)
        XCTAssertNil(browser.syncFailure(in: .bilibili))
        XCTAssertNil(browser.syncFailure(in: .dia))
        XCTAssertEqual(browser.items(in: nil), [])
        XCTAssertEqual(transport.requested, [], "进目录不联网")
    }

    /// 没有清单可列时，tab 条位置上那一行字各来源说各的：B 站的登录态不能写在 Dia 下面
    /// （此前只看 B 站的状态，B 站登录过期时 Dia 页面顶部写着「还没有登录 B 站」）
    func testStatusLineIsPerSection() async {
        XCTAssertEqual(browser.statusLine(in: .bilibili), "还没有同步过")
        XCTAssertEqual(browser.statusLine(in: .dia), "还没有同步过")

        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":0,"data":{"isLogin":false}}"#
        await browser.sync(section: .bilibili)

        XCTAssertEqual(browser.bilibiliState, .loggedOut)
        XCTAssertEqual(browser.statusLine(in: .bilibili), "还没有登录 B 站")
        XCTAssertEqual(browser.statusLine(in: .dia), "还没有同步过", "Dia 不要登录，下面不出 B 站的状态")
    }

    /// 给手机的同步状态与 Mac 上这个目录说的一致：B 站登录过期 = 登录入口 + 原因；Dia 不受牵连
    func testRemoteSyncStateMirrorsTheMac() async {
        XCTAssertEqual(browser.remoteSyncState(for: .bilibili), RemoteReadModels.SourceSyncState())

        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":0,"data":{"isLogin":false}}"#
        await browser.sync(section: .bilibili)

        XCTAssertEqual(
            browser.remoteSyncState(for: .bilibili),
            RemoteReadModels.SourceSyncState(loginRequired: true, syncFailure: "B 站未登录或登录已过期")
        )
        XCTAssertEqual(browser.remoteSyncState(for: .dia), RemoteReadModels.SourceSyncState(), "B 站的事不算到 Dia 头上")
    }

    // MARK: 同步

    /// 同步 B 站：各收藏夹 + 稍后再看都拉下来、按夹名记来源标签，整份存成快照；
    /// 库里一条不多——同步只保存列表，不收任何东西
    func testSyncBilibiliSavesEveryShelfAndCollectsNothing() async throws {
        stubBilibili(watchLater: [video("BV1GJ411x7h7", title: "视频一"), video("BV1GJ411x7h8", title: "视频二")])

        await browser.sync(section: .bilibili)

        XCTAssertEqual(browser.bilibiliState, .loggedIn)
        XCTAssertNil(browser.syncFailure(in: .bilibili))
        XCTAssertEqual(browser.lastSyncOutcome(in: .bilibili), .synced)
        let shelves = browser.shelves(in: .bilibili)
        XCTAssertEqual(shelves.map(\.title), ["前端教程", "默认收藏夹", "稍后再看"])
        XCTAssertEqual(shelves.map(\.count), [1, 0, 2], "条数是实际拉到的")
        let folderItems = browser.items(in: frontEndShelf)
        XCTAssertEqual(folderItems.map(\.title), ["夹内视频"])
        XCTAssertEqual(folderItems.first?.sourceTag, "B站收藏夹/前端教程")
        XCTAssertEqual(folderItems.first?.url, "https://www.bilibili.com/video/BV1xx411c7mD", "条目链接落 canonical 视频页")
        XCTAssertEqual(browser.items(in: watchLaterShelf).map(\.title), ["视频一", "视频二"])
        XCTAssertTrue(library.items.isEmpty, "同步不收任何东西")
        XCTAssertEqual(browser.runner.phase, .idle, "同步不起收藏的队列")
        // 列表落了盘
        let saved = try XCTUnwrap(store.load(.bilibili))
        XCTAssertEqual(saved.itemCount, 3)
        XCTAssertEqual(saved.shelves.map(\.shelf.title), ["前端教程", "默认收藏夹", "稍后再看"])
        XCTAssertEqual(browser.syncToken, 1, "同步完成一次，视图据此出提示")
    }

    /// 进目录看的就是保存的那份：另开一次应用（新的来源浏览器、B 站一个回复都不登记）照样看得到，且不联网
    func testSavedListIsWhatTheDirectoryShowsWithoutNetwork() async throws {
        stubBilibili()
        await browser.sync(section: .bilibili)
        let saved = try XCTUnwrap(store.load(.bilibili))
        let freshTransport = TransportStub()
        let fresh = makeBrowser(via: freshTransport)

        fresh.load(section: .bilibili)

        XCTAssertEqual(fresh.shelves(in: .bilibili).map(\.title), ["前端教程", "默认收藏夹", "稍后再看"])
        XCTAssertEqual(fresh.items(in: frontEndShelf).map(\.title), ["夹内视频"])
        XCTAssertEqual(fresh.bilibiliState, .loggedIn)
        XCTAssertEqual(fresh.savedSnapshot(for: .bilibili), saved, "手机端读的就是这一份")
        XCTAssertEqual(freshTransport.requested, [], "进目录不联网")
    }

    /// B 站没登录：记成未登录（界面换登录入口），不保存任何列表
    func testBilibiliLoggedOutOnSyncLeavesNoSavedList() async {
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] = #"{"code":0,"data":{"isLogin":false}}"#

        await browser.sync(section: .bilibili)

        XCTAssertEqual(browser.bilibiliState, .loggedOut)
        XCTAssertEqual(browser.syncFailure(in: .bilibili), "B 站未登录或登录已过期")
        XCTAssertFalse(browser.hasSnapshot(.bilibili))
        XCTAssertTrue(browser.shelves(in: .bilibili).isEmpty)
        XCTAssertNil(store.load(.bilibili))
    }

    /// 同步失败（风控）：做不成时旧列表原样留着——网格照常可看，盘上的快照也没被覆盖
    func testFailedBilibiliSyncKeepsThePreviousList() async {
        stubBilibili()
        await browser.sync(section: .bilibili)
        let before = browser.savedSnapshot(for: .bilibili)

        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] =
            #"{"code":-352,"message":"风控校验失败","data":null}"#
        await browser.sync(section: .bilibili)

        XCTAssertEqual(browser.bilibiliState, .failed("B 站风控拦截（风控校验失败）——稍等几分钟再试"))
        XCTAssertTrue(browser.syncFailure(in: .bilibili)?.contains("风控") == true)
        XCTAssertEqual(browser.shelves(in: .bilibili).map(\.title), ["前端教程", "默认收藏夹", "稍后再看"])
        XCTAssertEqual(browser.savedSnapshot(for: .bilibili), before, "盘上的快照没被覆盖")
        XCTAssertEqual(browser.syncToken, 2)
    }

    /// 一个来源没同步做成，只记在那个来源上：不出现在另一个来源的页面下，
    /// 另一个来源同步成功也不会把它抹掉（此前只记一份，B 站的失败会写进 Dia 的页面、又被 Dia 的成功抹掉）
    func testSyncFailureIsRecordedPerSection() async {
        // B 站先成功一次（有保存的列表），再撞风控
        stubBilibili()
        await browser.sync(section: .bilibili)
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] =
            #"{"code":-352,"message":"风控校验失败","data":null}"#
        await browser.sync(section: .bilibili)

        XCTAssertTrue(browser.syncFailure(in: .bilibili)?.contains("风控") == true)
        XCTAssertNil(browser.syncFailure(in: .dia), "B 站的失败不出在 Dia 的页面下")
        XCTAssertEqual(browser.lastSyncOutcome(in: .bilibili), .synced, "没做成时，上一次做成的结果不变")
        XCTAssertNil(browser.lastSyncOutcome(in: .dia))

        await browser.sync(section: .dia)

        XCTAssertTrue(browser.syncFailure(in: .bilibili)?.contains("风控") == true, "Dia 同步成功，不抹掉 B 站的失败")
        XCTAssertNil(browser.syncFailure(in: .dia))
        XCTAssertEqual(browser.lastSyncOutcome(in: .dia), .synced)
    }

    /// 同步 Dia：各顶层收藏夹（含子文件夹里的）→ 书签栏直属的 → 打开的网址里不在书签的；
    /// 与书签是同一个网址的标签页、本地文件、浏览器内部页都不列
    func testSyncDiaSavesBookmarksBarAndOpenTabs() async throws {
        replay.bookmarks = try bookmarks()
        replay.tabs = [
            tab("d1", "Develop", "https://example.com/a", title: "标题 A"),
            tab("d2", "Develop", "https://example.com/dup", title: "与书签重复"),
            tab("d3", "Develop", "https://www.example.com/dup/", title: "同一链接的另一种写法"),
            tab("d4", "Develop", "file:///Users/me/local.html", title: "本地文件"),
            tab("d5", "Develop", "dia://start", title: "浏览器内部页"),
        ]

        await browser.sync(section: .dia)

        XCTAssertNil(browser.syncFailure(in: .dia))
        XCTAssertEqual(browser.lastSyncOutcome(in: .dia), .synced)
        let shelves = browser.shelves(in: .dia)
        XCTAssertEqual(shelves.map(\.title), ["Develop", "移动设备书签", "书签栏", "打开的网址"])
        XCTAssertEqual(shelves.map(\.count), [2, 1, 1, 1])
        XCTAssertEqual(browser.items(in: openTabsShelf).map(\.title), ["标题 A"])
        XCTAssertEqual(try browser.items(in: element(shelves, 1)).map(\.title), ["Mobile one"])
        XCTAssertEqual(try browser.items(in: element(shelves, 2)).map(\.title), ["Loose"])
        XCTAssertEqual(try XCTUnwrap(store.load(.dia)).itemCount, 5)
        XCTAssertTrue(library.items.isEmpty, "同步不收任何东西")
    }

    /// Dia 没在运行：书签照样同步，「打开的网址」这次是空的，结果里说明——不算失败
    func testSyncDiaWithoutDiaRunningStillSavesBookmarks() async throws {
        replay.tabError = DiaTabReaderError.notRunning
        replay.bookmarks = try bookmarks()

        await browser.sync(section: .dia)

        XCTAssertNil(browser.syncFailure(in: .dia))
        XCTAssertEqual(browser.lastSyncOutcome(in: .dia), .syncedOpenTabsUnavailable)
        XCTAssertEqual(browser.shelves(in: .dia).map(\.title), ["Develop", "移动设备书签", "书签栏", "打开的网址"])
        XCTAssertEqual(browser.items(in: openTabsShelf).count, 0)
        XCTAssertEqual(try XCTUnwrap(store.load(.dia)).itemCount, 4)
    }

    /// 读不出来的 Dia 书签文件如实带在快照里（页面说明行用）；没有书签时只剩「打开的网址」一页
    func testUnreadableBookmarkFilesAreCarriedInTheSnapshot() async {
        replay.bookmarks = DiaBookmarkLibrary(roots: [], unreadable: ["Bookmarks(坏文件)"])

        await browser.sync(section: .dia)

        XCTAssertEqual(browser.unreadableBookmarkFiles(in: .dia), ["Bookmarks(坏文件)"])
        XCTAssertEqual(browser.unreadableBookmarkFiles(in: .bilibili), [])
        XCTAssertEqual(browser.shelves(in: .dia).map(\.title), ["打开的网址"])
    }

    // MARK: 多选

    func testSelectingPickAllAndSwitchingShelf() async throws {
        stubBilibili(watchLater: [
            video("BV1GJ411x7h7", title: "一"), video("BV1GJ411x7h8", title: "二"), video("BV1GJ411x7h9", title: "三"),
        ])
        await browser.sync(section: .bilibili)
        browser.selectShelf(watchLaterShelf)
        XCTAssertEqual(browser.activeShelf(in: .bilibili)?.kind, .bilibiliWatchLater)
        let items = browser.items(in: browser.activeShelf(in: .bilibili))
        XCTAssertEqual(items.count, 3)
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

        // 换清单：多选退出，勾的不带过去
        browser.togglePicked(first)
        browser.selectShelf(frontEndShelf)
        XCTAssertFalse(browser.isSelecting)
        XCTAssertTrue(browser.selectedItemIDs.isEmpty)

        browser.isSelecting = true
        browser.togglePicked(first)
        browser.isSelecting = false
        XCTAssertTrue(browser.selectedItemIDs.isEmpty, "退出多选，勾的都清掉")
    }
}

// MARK: - 收藏（用户自己点的动作：详情里的「收藏」，或多选后「收藏」）

extension SourceBrowserTests {
    /// 「打开的网址」全选后收：只收该收的那几条、同一条链接只收一次、都在「待整理」、来源 .sync、tags 是来源标签；
    /// 库里已有的那一条如实计成「已在库」；同一批再收一次一条不新增。
    func testCollectOpenTabsOnceIntoInbox() async throws {
        let existingURL = "https://example.com/existing"
        let existing = try library.create(WikiItem(
            id: WikiID.derive(from: URLNormalizer.key(existingURL)), title: "库里已有的", url: existingURL, type: .article
        ))
        replay.bookmarks = try bookmarks()
        replay.tabs = [
            tab("d1", "Develop", "https://example.com/a", title: "标题 A"),
            tab("d2", "Develop", "https://example.com/dup", title: "与书签重复"),
            tab("d3", "Develop", "https://www.example.com/dup/", title: "同一链接的另一种写法"),
            tab("d4", "Develop", existingURL, title: "库里已有"),
            tab("d5", "Develop", "file:///Users/me/local.html", title: "本地文件"),
            tab("d6", "Develop", "dia://start", title: "浏览器内部页"),
        ]
        await browser.sync(section: .dia)
        let items = browser.items(in: openTabsShelf)
        XCTAssertEqual(items.map(\.title), ["标题 A", "库里已有"], "与书签重复的网址、本地文件、浏览器内部页都不在页面上")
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
        XCTAssertEqual(collected.title, "标题 A", "清单自带的标题显式传入，比抓取的新鲜")
        XCTAssertEqual(collected.path.hasPrefix("_inbox/"), true, "收进来的都在「待整理」")
        XCTAssertEqual(collected.source, .sync)
        XCTAssertEqual(collected.body, "", "只收元数据，正文留给之后")
        XCTAssertEqual(collected.tags, ["Dia/Develop"])
        XCTAssertEqual(collected.site, "示例站")
        XCTAssertNil(library.items.first { $0.url?.hasPrefix("file:") == true }, "本地文件不成条目")
        XCTAssertEqual(try XCTUnwrap(library.item(id: existing.id)).title, "库里已有的", "已在库的不动")

        // 同一批再收一次：两条都已在库，一条不新增，也不起跑队列
        browser.collect(items)
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(existing: 2))
        XCTAssertEqual(browser.reportToken, 2)
        XCTAssertEqual(library.items.count, 2)
        XCTAssertEqual(browser.runner.phase, .finished, "全是已在库时直接出结果，队列不起跑")
    }

    /// 收藏夹里的书签：整页全选，标签按书签所在的文件夹路径记；子文件夹里的书签也在这一页里
    func testCollectBookmarkShelfItems() async throws {
        replay.bookmarks = try bookmarks()
        await browser.sync(section: .dia)
        let develop = try XCTUnwrap(browser.shelves(in: .dia).first)
        XCTAssertEqual(develop.id, developShelfID)
        let items = browser.items(in: develop)
        browser.isSelecting = true
        browser.pickAll(in: items)
        browser.collect(browser.pickedItems(in: items))
        await waitUntil { self.browser.runner.phase == .finished }

        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 2))
        XCTAssertEqual(library.items.count, 2)
        let gitExplorer = try element(items, 0)
        XCTAssertEqual(browser.libraryItem(for: gitExplorer)?.title, "Git Explorer")
        XCTAssertEqual(browser.libraryItem(for: gitExplorer)?.tags, ["书签/Develop"], "书签按文件夹路径记")
        XCTAssertEqual(browser.libraryItem(for: gitExplorer)?.source, .sync)
        let cheatsheet = try element(items, 1)
        XCTAssertEqual(browser.libraryItem(for: cheatsheet)?.title, "Cheatsheet")
        XCTAssertEqual(browser.libraryItem(for: cheatsheet)?.tags, ["书签/Develop/Quick Reference"])
    }

    func testCollectWatchLaterAndFavoriteFolderVideos() async throws {
        stubBilibili(watchLater: [video("BV1GJ411x7h7", title: "视频标题")])
        await browser.sync(section: .bilibili)

        let later = browser.items(in: watchLaterShelf)
        browser.collect(later)
        await waitUntil { self.browser.runner.phase == .finished }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        let firstLater = try element(later, 0)
        let laterItem = try XCTUnwrap(browser.libraryItem(for: firstLater))
        XCTAssertEqual(laterItem.url, "https://www.bilibili.com/video/BV1GJ411x7h7", "条目链接落 canonical 视频页")
        XCTAssertEqual(laterItem.tags, ["稍后再看"])
        XCTAssertEqual(laterItem.type, .videoLink)
        XCTAssertEqual(laterItem.title, "视频标题")
        XCTAssertEqual(laterItem.source, .sync)

        let favorites = browser.items(in: frontEndShelf)
        browser.collect(favorites)
        await waitUntil { self.browser.reportToken == 2 }
        XCTAssertEqual(browser.runner.phase, .finished, "收藏应在超时前跑完")
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        let firstFavorite = try element(favorites, 0)
        let favorite = try XCTUnwrap(browser.libraryItem(for: firstFavorite))
        XCTAssertEqual(favorite.tags, ["B站收藏夹/前端教程"], "收藏夹的视频按夹名记")
        XCTAssertEqual(favorite.type, .videoLink)
        XCTAssertEqual(favorite.cover, "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg", "列表自带的封面直接带上")
    }

    func testCollectedTypesFollowTheLibraryConvention() async {
        // 库里存量：GitHub 仓库 / Product Hunt 产品页是「产品」，普通网页是「文章」
        replay.tabs = [
            tab("d1", "Develop", "https://github.com/apple/swift-argument-parser"),
            tab("d2", "Develop", "https://www.producthunt.com/products/linear"),
            tab("d3", "Develop", "https://example.com/post/how-to"),
        ]
        await browser.sync(section: .dia)
        let sources = browser.items(in: openTabsShelf)
        browser.collect(sources)
        await waitUntil { self.browser.runner.phase == .finished }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 3))
        for source in sources {
            let expected: ItemType = source.url.hasPrefix("https://example.com") ? .article : .product
            XCTAssertEqual(browser.libraryItem(for: source)?.type, expected, source.url)
        }
    }

    /// 收藏不动保存的列表；收藏过的那一条再同步也还在列表里，只是标成已在库
    func testCollectingLeavesTheSavedListUntouched() async throws {
        stubBilibili(watchLater: [video("BV1GJ411x7h7", title: "视频一")])
        await browser.sync(section: .bilibili)
        let saved = browser.savedSnapshot(for: .bilibili)
        let later = browser.items(in: watchLaterShelf)

        browser.collect(later)
        await waitUntil { self.browser.runner.phase == .finished }

        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        XCTAssertEqual(browser.savedSnapshot(for: .bilibili), saved, "收藏不动保存的列表")
        XCTAssertTrue(try browser.isInLibrary(element(later, 0)))

        await browser.sync(section: .bilibili)
        XCTAssertEqual(browser.items(in: watchLaterShelf).map(\.title), ["视频一"], "收藏过的还在列表里")
        XCTAssertTrue(try browser.isInLibrary(element(browser.items(in: watchLaterShelf), 0)))
        XCTAssertEqual(library.items.count, 1, "再同步一次，库里不多出任何条目")
    }

    /// 收藏还在跑时点同步：不起同步（同一条队列，一次只跑一个）
    func testSyncIsRefusedWhileCollecting() async {
        fetcher.delay = .milliseconds(200)
        replay.tabs = [tab("d1", "Develop", "https://example.com/a", title: "标题 A")]
        await browser.sync(section: .dia)
        XCTAssertEqual(browser.syncToken, 1)
        browser.collect(browser.items(in: openTabsShelf))
        XCTAssertTrue(browser.isCollecting, "抓取慢，收藏还在跑")

        await browser.sync(section: .dia)

        XCTAssertEqual(browser.syncToken, 1, "收藏进行中，同步被挡住")
        await waitUntil { !self.browser.isCollecting }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        XCTAssertEqual(browser.syncToken, 1)
    }

    /// 收藏进行中退不出多选：进度与「停止」只在多选条里，退出了后台还在收、却停不了。
    /// 「取消」、切清单、Esc 走的都是同一个开关，所以在这里守住
    func testSelectingCannotBeLeftWhileCollecting() async {
        fetcher.delay = .milliseconds(200)
        replay.tabs = [tab("d1", "Develop", "https://example.com/a", title: "标题 A")]
        await browser.sync(section: .dia)
        browser.isSelecting = true
        browser.pickAll(in: browser.items(in: openTabsShelf))
        browser.collect(browser.pickedItems(in: browser.items(in: openTabsShelf)))
        XCTAssertTrue(browser.isCollecting, "抓取慢，收藏还在跑")

        browser.isSelecting = false
        XCTAssertTrue(browser.isSelecting, "收藏进行中，退不出多选")
        browser.selectShelf(openTabsShelf)
        XCTAssertTrue(browser.isSelecting, "切清单也退不出")

        await waitUntil { !self.browser.isCollecting }
        XCTAssertEqual(browser.lastReport, SourceBrowser.CollectReport(created: 1))
        XCTAssertFalse(browser.isSelecting, "收完自动退出多选")
        XCTAssertTrue(browser.selectedItemIDs.isEmpty)
    }

    /// 详情里的「在资料库中查看」：回到「全部」并选中那一条
    func testRevealInLibrarySelectsTheItemUnderAll() async throws {
        let url = "https://example.com/a"
        let entry = try library.create(WikiItem(id: WikiID.derive(from: URLNormalizer.key(url)), title: "A", url: url, type: .article))
        replay.tabs = [tab("d1", "Develop", url, title: "A")]
        await browser.sync(section: .dia)
        let source = try XCTUnwrap(browser.items(in: openTabsShelf).first)
        library.scope = .source(.dia)
        library.query = "搜不到它的词"
        browser.select(source)
        browser.isSelecting = true

        browser.revealInLibrary(source)

        XCTAssertEqual(library.scope, .all)
        XCTAssertEqual(library.query, "", "被搜索词挡住时先清搜索")
        XCTAssertEqual(library.selectedID, entry.id)
        XCTAssertNil(browser.selectedItem)
        XCTAssertFalse(browser.isSelecting)
    }
}

// MARK: - 快照存取（SourceSnapshotStore）

extension SourceBrowserTests {
    func testSnapshotStoreRoundTrip() throws {
        let syncedAt = Date(timeIntervalSince1970: 1_760_000_000)
        let snapshot = SourceSnapshot(
            syncedAt: syncedAt,
            shelves: [
                SourceSnapshot.Shelf(shelf: openTabsShelf, items: [SourceItem(tab: tab("t1", "Develop", "https://example.com/a"))]),
            ],
            unreadableBookmarkFiles: []
        )

        var writes = 0
        library.onWrite = { writes += 1 }

        try store.save(snapshot, for: .dia)

        XCTAssertEqual(store.load(.dia), snapshot)
        XCTAssertNil(store.load(.bilibili), "一个来源一份，互不影响")
        let file = root.appending(path: "_sources/dia.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "存在资料库里，才会随资料库同步到 GitHub")
        XCTAssertEqual(writes, 1, "算一次资料库写入：GitHub 同步据此起倒计时")
    }

    /// 旧位置（App Support）的列表：比资料库里的新就搬进来，旧了就留资料库的；搬过一次不再有事可做
    func testLegacyListsMoveIntoTheLibrary() throws {
        func list(_ title: String, at seconds: TimeInterval) -> SourceSnapshot {
            SourceSnapshot(syncedAt: Date(timeIntervalSince1970: seconds), shelves: [
                SourceSnapshot.Shelf(shelf: openTabsShelf, items: [SourceItem(tab: tab("t", "Develop", "https://example.com/\(title)"))]),
            ])
        }
        let legacy = root.appending(path: "legacy", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let newer = list("newer", at: 2000)
        let kept = list("kept", at: 3000)
        try newer.encoded().write(to: legacy.appending(path: "dia.json"))
        try list("stale", at: 1000).encoded().write(to: legacy.appending(path: "github.json"))
        try Data("not json".utf8).write(to: legacy.appending(path: "bilibili.json"))
        try store.save(list("older", at: 1000), for: .dia)
        try store.save(kept, for: .github)

        try store.adoptLegacyLists(from: legacy)

        XCTAssertEqual(store.load(.dia), newer)
        XCTAssertEqual(store.load(.github), kept, "资料库里的更新，不能被旧的盖掉")
        XCTAssertNil(store.load(.bilibili))
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: legacy.path),
            ["bilibili.json"],
            "搬完的删掉；读不出来的不动"
        )
    }

    /// GitHub 同步取回了另一台 Mac 存的列表：已经打开过的目录也要换成新的，新列表里没有的不能还开着详情、还勾着
    func testReloadShowsTheListPulledFromAnotherMac() async throws {
        replay.bookmarks = try bookmarks()
        await browser.sync(section: .dia)
        let shelf = try element(browser.shelves(in: .dia), 0)
        let gone = try element(browser.items(in: shelf), 0)
        browser.select(gone)
        let pulled = SourceSnapshot(shelves: [
            SourceSnapshot.Shelf(shelf: openTabsShelf, items: [SourceItem(tab: tab("t1", "Develop", "https://example.com/other"))]),
        ])
        try store.save(pulled, for: .dia)
        XCTAssertNotEqual(browser.savedSnapshot(for: .dia), pulled, "摆布置：内存里还是旧的")

        browser.reloadSavedLists()

        XCTAssertEqual(browser.savedSnapshot(for: .dia), pulled)
        XCTAssertNil(browser.selectedItem)
        XCTAssertFalse(browser.hasSnapshot(.github), "没打开过的目录不动")
    }

    /// 这台 Mac 没登录过 B 站，列表是另一台存的：照样能看
    func testReloadShowsBilibiliListWithoutLoginHere() throws {
        browser.load(section: .bilibili)
        XCTAssertEqual(browser.bilibiliState, .neverSynced)
        try store.save(SourceSnapshot(shelves: [SourceSnapshot.Shelf(shelf: watchLaterShelf, items: [])]), for: .bilibili)

        browser.reloadSavedLists()

        XCTAssertEqual(browser.bilibiliState, .loggedIn)
        XCTAssertEqual(browser.shelves(in: .bilibili).count, 1)
    }

    /// 没同步过、文件坏了、格式版本对不上：都当没有
    func testSnapshotStoreReturnsNilForMissingBrokenOrOlderFiles() throws {
        XCTAssertNil(store.load(.bilibili), "没同步过")

        try library.saveSourceList(Data("not json".utf8), named: SourceSnapshotStore.fileName(for: .bilibili))
        XCTAssertNil(store.load(.bilibili), "文件坏了")

        var older = SourceSnapshot(shelves: [])
        older.version = 0
        try store.save(older, for: .bilibili)
        XCTAssertNil(store.load(.bilibili), "格式版本对不上当没有")
    }
}

// MARK: - 布景与辅助

extension SourceBrowserTests {
    /// 建来源浏览器：列表存进临时资料库；Dia 两个来源走回放、B 站走传输层桩、收录服务用抓取桩且来源记 .sync（闭包只抓回放数据）。
    /// via 换一个传输桩：验「进目录不联网」时给它一个什么回复都没登记的
    private func makeBrowser(via viaTransport: TransportStub? = nil) -> SourceBrowser {
        let dia: DiaReplay = replay
        let stub: TransportStub = viaTransport ?? transport
        let fetch: FetcherStub = fetcher
        let credentialRoot: URL = root
        let ghTransport: GitHubTransportStub = githubTransport
        let gh: GitHubReplay = github
        return SourceBrowser(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: fetch, defaultSource: .sync),
            bilibiliTransport: stub,
            // 会话用临时目录里的凭证文件：测试绝不碰真实登录态
            bilibiliSession: BilibiliSession(store: BilibiliCredentialStore(baseURL: credentialRoot)),
            // GitHub 同理：令牌不问真实的 gh，接口按游标回放
            github: GitHubStarsClient(transport: ghTransport, tokenProvider: {
                if let error = gh.error {
                    throw error
                }
                return gh.token
            }),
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
    /// Cheatsheet 的地址与 tab 的 Dup 是同一条链接的另一种写法（http、大写路径）。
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

    /// 登记「已登录（mid 42）+ 两个收藏夹 + 各夹内容 + 稍后再看」：一次同步 B 站要打的接口全在这
    private func stubBilibili(watchLater videos: [String] = []) {
        transport.replies[TransportStub.key(BilibiliClient.navPath, [:])] =
            #"{"code":0,"message":"0","data":{"isLogin":true,"mid":42,"uname":"测试用户"}}"#
        transport.replies[TransportStub.key(BilibiliClient.folderListPath, ["up_mid": "42"])] =
            #"{"code":0,"data":{"count":2,"list":[{"id":100,"title":"前端教程","media_count":64},{"id":101,"title":"","media_count":3}]}}"#
        stubFolder()
        stubEmptyFolder(id: 101)
        stubWatchLater(videos)
    }

    /// 登记「前端教程」收藏夹的第 1 页（一条）。形状照真实返回（2026-11-28 公开收藏夹实测）：
    /// 列表键是 medias，条目用 upper / intro / cover
    private func stubFolder() {
        let query = ["media_id": "100", "pn": "1", "ps": "20", "keyword": "", "order": "mtime", "type": "0", "tid": "0", "platform": "web"]
        let clip = """
        {"id": 1, "type": 2, "title": "夹内视频", "cover": "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg", "intro": "视频简介", "duration": 630, "upper": {"mid": 7, "name": "某 UP 主"}, "bvid": "BV1xx411c7mD"}
        """
        transport.replies[TransportStub.key(BilibiliClient.folderVideosPath, query)] =
            #"{"code":0,"message":"OK","data":{"info":{"id":100,"media_count":1},"medias":[\#(clip.trimmingCharacters(in: .whitespacesAndNewlines))],"has_more":false,"ttl":1}}"#
    }

    /// 登记一个空收藏夹的第 1 页（medias 为 null，没有下一页）
    private func stubEmptyFolder(id: Int64) {
        let query = ["media_id": String(id), "pn": "1", "ps": "20", "keyword": "", "order": "mtime", "type": "0", "tid": "0", "platform": "web"]
        transport.replies[TransportStub.key(BilibiliClient.folderVideosPath, query)] =
            #"{"code":0,"message":"OK","data":{"info":{"id":\#(id),"media_count":0},"medias":null,"has_more":false,"ttl":1}}"#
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

    /// 第 n 个（条目或清单都行）；不够数时报失败并抛出——直接下标越界会崩掉整个测试进程，后面的用例全成「没跑」。
    /// 叫 element 不叫 item：测试里满地都是 `let item = …`，同名会被局部变量遮蔽（2026-11-28 实录）
    private func element<T>(
        _ items: [T],
        _ index: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> T {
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
