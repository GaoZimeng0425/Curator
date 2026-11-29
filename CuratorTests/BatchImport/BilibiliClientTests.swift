@testable import Curator
import XCTest

// MARK: - B 站接口客户端（分页 / 解码 / 错误归类；传输层回放桩）

//
// 返回形状一律取真实数据（2026-11-28 用户：「把所有 bili 的接口都对一遍」，参照 BiliSail）：
// 收藏夹清单 / 内容的形状来自不登录就能请求的公开收藏夹实测（列表键是 medias，空夹时为 null）；
// 稍后再看要登录才看得到，形状取接口文档与 BiliSail 的读法（一次给完、封面键 pic、空时 list 为 null）。
// 教训：此前样本是照着自己写的键名编的（medialist），测试全绿、真机必挂——样本不许再手编。

@MainActor
final class BilibiliClientTests: XCTestCase {
    /// 按请求路径 + 查询参数回放；没登记的请求直接抛——顺带证明「多打了一次不该打的请求」
    private final class StubTransport: BilibiliTransport {
        var replies: [String: String] = [:]
        var requestedPages: [String] = []

        static func key(_ path: String, _ query: [String: String]) -> String {
            path + "?" + query.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        }

        func get(_ path: String, query: [String: String]) async throws -> Data {
            requestedPages.append(query["pn"] ?? "-")
            guard let body = replies[Self.key(path, query)] else {
                throw BilibiliAPIError.api(code: -404, message: "桩没登记这个请求")
            }
            return Data(body.utf8)
        }
    }

    private let signedIn = #"{"code":0,"message":"0","data":{"isLogin":true,"mid":42,"uname":"测试用户"}}"#
    private let folderQuery = ["media_id": "100", "pn": "1", "ps": "20", "keyword": "", "order": "mtime", "type": "0", "tid": "0", "platform": "web"]

    /// 收藏夹里的一条（键名照真实返回：title / cover / intro / duration / upper / bvid）
    private func favorite(_ bvid: String) -> String {
        """
        { "id": 97843152, "type": 2, "title": "视频 \(bvid)", "cover": "http://i1.hdslb.com/bfs/archive/\(bvid).jpg", "intro": "夹内简介", "page": 2, "duration": 1886, "upper": {"mid": 369750017, "name": "某 UP 主"}, "attr": 0, "bvid": "\(bvid)" }
        """
    }

    /// 稍后再看里的一条（键名照接口文档：title / pic / desc / duration / owner / bvid）
    private func watched(_ bvid: String) -> String {
        """
        { "aid": 200333024, "pic": "http://i1.hdslb.com/bfs/archive/\(bvid).jpg", "title": "视频 \(bvid)", "desc": "稍后再看的简介", "duration": 630, "owner": {"mid": 7, "name": "某 UP 主"}, "progress": 0, "bvid": "\(bvid)" }
        """
    }

    /// 一页收藏夹内容的外壳（键名与嵌套照真实返回：data = { info, medias, has_more, ttl }）
    private func folderPage(_ items: String, hasMore: String = "true", mediaCount: String = "3") -> String {
        #"{"code":0,"message":"OK","ttl":1,"data":{"info":{"id":100,"mid":42,"attr":0,"title":"夹名","media_count":\#(mediaCount),"upper":{"mid":42}},"medias":[\#(items)],"has_more":\#(hasMore),"ttl":1700000000}}"#
    }

    private func registered(_ replies: [(String, [String: String], String)]) -> StubTransport {
        let stub = StubTransport()
        for (path, query, body) in replies {
            stub.replies[StubTransport.key(path, query)] = body
        }
        return stub
    }

    // MARK: 登录态

    func testSignedInAccountIsDecoded() async throws {
        let stub = registered([(BilibiliClient.navPath, [:], signedIn)])

        let account = try await BilibiliClient(transport: stub).refreshAccount()

        XCTAssertEqual(account, BilibiliAccount(mid: 42, uname: "测试用户"))
    }

    func testSignedOutNavIsReportedAsNotLoggedIn() async {
        // nav 对未登录也回 code=0，只是 isLogin=false
        let stub = registered([(BilibiliClient.navPath, [:], #"{"code":0,"data":{"isLogin":false}}"#)])

        await assertThrows(try await BilibiliClient(transport: stub).refreshAccount(), equals: .notLoggedIn)
    }

    // MARK: 稍后再看（一次给完，不分页）

    func testWatchLaterIsOneRequestAndKeepsOneCopyPerVideo() async throws {
        // 2026-11-28 改：此前走 /toview/web 按页取；BiliSail 与接口文档都是一次给完
        let list = [watched("BV1aaaaaaaa1"), watched("BV1bbbbbbbb1"), watched("BV1aaaaaaaa1")].joined(separator: ",")
        let stub = registered([(BilibiliClient.watchLaterPath, [:], #"{"code":0,"data":{"count":3,"list":[\#(list)]}}"#)])

        let videos = try await BilibiliClient(transport: stub).watchLater()

        XCTAssertEqual(videos.map(\.bvid), ["BV1aaaaaaaa1", "BV1bbbbbbbb1"], "同一个视频只留一条")
        XCTAssertEqual(stub.requestedPages, ["-"], "不带页码，只请求一次")
    }

    func testEmptyWatchLaterHasNullList() async throws {
        let stub = registered([(BilibiliClient.watchLaterPath, [:], #"{"code":0,"data":{"count":0,"list":null}}"#)])

        let videos = try await BilibiliClient(transport: stub).watchLater()

        XCTAssertEqual(videos, [])
    }

    func testWatchLaterDecodesOwnerDescAndPicCover() async throws {
        let stub = registered([(BilibiliClient.watchLaterPath, [:], #"{"code":0,"data":{"count":1,"list":[\#(watched("BV1aaaaaaaa1"))]}}"#)])

        let videos = try await BilibiliClient(transport: stub).watchLater()
        let item = try XCTUnwrap(videos.first)

        XCTAssertEqual(item.author, "某 UP 主", "稍后再看的作者键是 owner")
        XCTAssertEqual(item.summary, "稍后再看的简介", "稍后再看的简介键是 desc")
        XCTAssertEqual(item.cover, "https://i1.hdslb.com/bfs/archive/BV1aaaaaaaa1.jpg", "稍后再看的封面键是 pic，升 https")
        XCTAssertEqual(item.duration, 630)
        XCTAssertEqual(item.canonicalURL, "https://www.bilibili.com/video/BV1aaaaaaaa1", "条目链接落 canonical 视频页")
    }

    func testNonVideoEntriesAreDropped() async throws {
        let audio = #"{"id": 5, "type": 12, "title": "音频", "owner": {"name": "x"}}"#
        let stub = registered([(BilibiliClient.watchLaterPath, [:], #"{"code":0,"data":{"count":1,"list":[\#(audio),\#(watched("BV1aaaaaaaa1"))]}}"#)])

        let videos = try await BilibiliClient(transport: stub).watchLater()

        XCTAssertEqual(videos.map(\.bvid), ["BV1aaaaaaaa1"], "没有 bvid 的非视频条目成不了视频条目")
    }

    // MARK: 收藏夹

    func testFavoriteFoldersAreRequestedWithOwnMid() async throws {
        let stub = registered([
            (BilibiliClient.navPath, [:], signedIn),
            (BilibiliClient.folderListPath, ["up_mid": "42"], #"{"code":0,"data":{"count":2,"list":[{"id":100,"title":"前端教程","media_count":64},{"id":101,"title":"","media_count":3}]}}"#),
        ])

        let folders = try await BilibiliClient(transport: stub).favoriteFolders()

        XCTAssertEqual(folders.map(\.id), [100, 101])
        XCTAssertEqual(folders.map(\.mediaCount), [64, 3])
        XCTAssertEqual(folders.map(\.displayName), ["前端教程", "默认收藏夹"], "空标题的默认夹给一个说得出口的名字")
    }

    func testFolderVideosReadMediasAndStopOnHasMoreFalse() async throws {
        // 真实返回的列表键是 medias——2026-11-28 之前这里写成 medialist，真机必挂（用户报「返回内容看不懂」）
        let stub = registered([(BilibiliClient.folderVideosPath, folderQuery, folderPage(favorite("BV1aaaaaaaa1"), hasMore: "false", mediaCount: "1"))])

        let videos = try await BilibiliClient(transport: stub).favoriteVideos(folderID: 100)

        XCTAssertEqual(videos.map(\.bvid), ["BV1aaaaaaaa1"])
        let item = try XCTUnwrap(videos.first)
        XCTAssertEqual(item.author, "某 UP 主", "收藏夹的作者键是 upper")
        XCTAssertEqual(item.summary, "夹内简介", "收藏夹的简介键是 intro")
        XCTAssertEqual(item.cover, "https://i1.hdslb.com/bfs/archive/BV1aaaaaaaa1.jpg")
        XCTAssertEqual(stub.requestedPages, ["1"], "has_more=false 后不再翻页")
    }

    func testEmptyFolderHasNullMedias() async throws {
        // 空收藏夹的真实返回（公开收藏夹实测）：info.media_count = 0，medias = null
        let body = #"{"code":0,"message":"OK","ttl":1,"data":{"info":{"id":100,"attr":0,"media_count":0},"medias":null,"has_more":false,"ttl":1}}"#
        let stub = registered([(BilibiliClient.folderVideosPath, folderQuery, body)])

        let videos = try await BilibiliClient(transport: stub).favoriteVideos(folderID: 100)

        XCTAssertEqual(videos, [])
        XCTAssertEqual(stub.requestedPages, ["1"])
    }

    func testFolderPaginatesUntilHasMoreFalse() async throws {
        let secondQuery = folderQuery.merging(["pn": "2"]) { _, new in new }
        let stub = registered([
            (BilibiliClient.folderVideosPath, folderQuery, folderPage("\(favorite("BV1aaaaaaaa1")), \(favorite("BV1bbbbbbbb1"))", hasMore: "true", mediaCount: "3")),
            (BilibiliClient.folderVideosPath, secondQuery, folderPage(favorite("BV1cccccccc1"), hasMore: "false", mediaCount: "3")),
        ])

        let videos = try await BilibiliClient(transport: stub).favoriteVideos(folderID: 100)

        XCTAssertEqual(videos.map(\.bvid), ["BV1aaaaaaaa1", "BV1bbbbbbbb1", "BV1cccccccc1"])
        XCTAssertEqual(stub.requestedPages, ["1", "2"])
    }

    func testFolderStopsOnceMediaCountIsReachedEvenIfHasMoreStaysTrue() async throws {
        // 第二页没登记：若不按 info.media_count 判断，就会多打一次并抛错
        let stub = registered([
            (BilibiliClient.folderVideosPath, folderQuery, folderPage(
                "\(favorite("BV1aaaaaaaa1")), \(favorite("BV1bbbbbbbb1")), \(favorite("BV1cccccccc1"))",
                hasMore: "true",
                mediaCount: "3"
            )),
        ])

        let videos = try await BilibiliClient(transport: stub).favoriteVideos(folderID: 100)

        XCTAssertEqual(videos.count, 3)
        XCTAssertEqual(stub.requestedPages, ["1"])
    }

    func testFolderHasMoreAsNumberIsUnderstood() async throws {
        // BiliSail 同时兼容 has_more 的 true/false 与 1/0
        let stub = registered([(BilibiliClient.folderVideosPath, folderQuery, folderPage(favorite("BV1aaaaaaaa1"), hasMore: "0", mediaCount: "\"1\""))])

        let videos = try await BilibiliClient(transport: stub).favoriteVideos(folderID: 100)

        XCTAssertEqual(videos.count, 1)
        XCTAssertEqual(stub.requestedPages, ["1"], "has_more=0 当作没有下一页；media_count 是数字字符串也认")
    }

    // MARK: 错误归类

    func testAPIErrorsAreClassified() async {
        struct APIErrorCase {
            let code: Int
            let message: String
            let expected: BilibiliAPIError
        }
        let cases = [
            APIErrorCase(code: -101, message: "账号未登录", expected: .notLoggedIn),
            APIErrorCase(code: -352, message: "风控校验失败", expected: .riskControlled("风控校验失败")),
            APIErrorCase(code: -412, message: "请求被拦截", expected: .riskControlled("请求被拦截")),
            APIErrorCase(code: -400, message: "请求错误", expected: .api(code: -400, message: "请求错误")),
        ]
        for test in cases {
            let stub = registered([(BilibiliClient.navPath, [:], #"{"code":\#(test.code),"message":"\#(test.message)","data":null}"#)])

            await assertThrows(try await BilibiliClient(transport: stub).refreshAccount(), equals: test.expected)
        }
    }

    func testNonJSONBodyIsMalformed() async {
        let stub = registered([(BilibiliClient.navPath, [:], "<html>被拦截页</html>")])

        await assertThrows(try await BilibiliClient(transport: stub).refreshAccount(), equals: .malformed)
    }

    func testMissingDataOnSuccessIsMalformed() async {
        let stub = registered([(BilibiliClient.navPath, [:], #"{"code":0,"data":null}"#)])

        await assertThrows(try await BilibiliClient(transport: stub).refreshAccount(), equals: .malformed)
    }

    func testClassifySpelling() {
        XCTAssertEqual(BilibiliAPIError.classify(code: -101, message: nil), .notLoggedIn)
        XCTAssertEqual(BilibiliAPIError.classify(code: -509, message: "x"), .riskControlled("x"))
        XCTAssertEqual(BilibiliAPIError.classify(code: -403, message: "访问权限不足"), .api(code: -403, message: "访问权限不足"))
        XCTAssertTrue(BilibiliAPIError.notLoggedIn.isNotLoggedIn)
    }

    // MARK: 辅助

    private func assertThrows(
        _ expression: @autoclosure () async throws -> some Any,
        equals expected: BilibiliAPIError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await expression()
            XCTFail("应当抛 \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? BilibiliAPIError, expected, file: file, line: line)
        }
    }
}
