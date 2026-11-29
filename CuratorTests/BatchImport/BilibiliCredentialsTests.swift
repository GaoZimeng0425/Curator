@testable import Curator
import XCTest

// MARK: - B 站登录凭证与扫码登录的纯逻辑（解析 / 拼装 / 落盘；不出网）

//
// 回复样例取自接口文档（bilibili-API-collect，docs/login/login_action/QR.md），
// 键名以 2026-11-28 的公开接口实测为准（申请回 url + qrcode_key；轮询回 data.code）。
// 真正登录后的返回形状要账号才能验，这里只钉纯函数。

@MainActor
final class BilibiliCredentialsTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        try await super.setUp()
        root = FileManager.default.temporaryDirectory
            .appending(path: "curator-bilibili-credentials-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        try await super.tearDown()
    }

    func testTicketFromGenerateReply() throws {
        let reply = #"{"code":0,"message":"OK","data":{"url":"https://account.bilibili.com/h5/account-h5/auth/scan-web?navhide=1&qrcode_key=8587cf8106a0b863c46d6bab913537f6","qrcode_key":"8587cf8106a0b863c46d6bab913537f6"}}"#
        let ticket = try BilibiliQRLogin.ticket(from: Data(reply.utf8))
        XCTAssertEqual(ticket.key, "8587cf8106a0b863c46d6bab913537f6")
        XCTAssertTrue(ticket.url.hasPrefix("https://account.bilibili.com/"), "二维码内容是给手机端扫的登录页")
    }

    func testGenerateReplyWithErrorCodeIsRejected() {
        let reply = #"{"code":-412,"message":"请求被拦截","data":null}"#
        XCTAssertThrowsError(try BilibiliQRLogin.ticket(from: Data(reply.utf8))) { error in
            XCTAssertEqual(error as? BilibiliAPIError, .riskControlled("请求被拦截"))
        }
    }

    func testPollStatusMapping() throws {
        func status(_ code: Int) throws -> BilibiliQRLogin.Status {
            let reply = #"{"code":0,"data":{"url":"","refresh_token":"","timestamp":0,"code":\#(code),"message":"x"}}"#
            return try BilibiliQRLogin.status(from: Data(reply.utf8))
        }
        XCTAssertEqual(try status(86101), .waiting, "未扫码")
        XCTAssertEqual(try status(86090), .scanned, "已扫码未确认")
        XCTAssertEqual(try status(0), .loggedIn)
        XCTAssertEqual(try status(86038), .expired, "二维码已失效")
        XCTAssertEqual(try status(99999), .expired, "不认识的码当失效：让用户刷新一张，而不是卡住")
    }

    func testCredentialsFromLoginCookies() throws {
        func cookie(_ name: String, _ value: String) -> HTTPCookie {
            HTTPCookie(properties: [.domain: ".bilibili.com", .path: "/", .name: name, .value: value])!
        }
        let credentials = try XCTUnwrap(BilibiliQRLogin.credentials(fromCookies: [
            cookie("buvid3", "x"), cookie("SESSDATA", "sess%2Cdata"), cookie("bili_jct", "jct"), cookie("DedeUserID", "42"),
        ]))
        XCTAssertEqual(credentials.sessdata, "sess%2Cdata", "值原样带回，不解码")
        XCTAssertEqual(credentials.biliJct, "jct")
        XCTAssertEqual(credentials.dedeUserID, "42")
        XCTAssertNil(BilibiliQRLogin.credentials(fromCookies: [cookie("SESSDATA", "only")]), "缺 bili_jct 不算凭证齐了")
    }

    func testCookieHeaderOnlyIncludesPresentFields() {
        var credentials = BilibiliCredentials(sessdata: "s", biliJct: "j", dedeUserID: "42")
        XCTAssertEqual(credentials.cookieHeader, "SESSDATA=s; bili_jct=j; DedeUserID=42")
        credentials.buvid3 = "b3"
        credentials.bNut = "1700000000"
        XCTAssertEqual(credentials.cookieHeader, "SESSDATA=s; bili_jct=j; DedeUserID=42; buvid3=b3; b_nut=1700000000")
    }

    func testCredentialStoreRoundTripAndPermissions() throws {
        let store = BilibiliCredentialStore(baseURL: root)
        XCTAssertNil(store.load(), "没登录过")

        let saved = BilibiliCredentials(sessdata: "s", biliJct: "j", dedeUserID: "42", buvid3: "b3", buvid4: "b4", bNut: "1700000000")
        try store.save(saved)
        XCTAssertEqual(store.load(), saved)
        let permissions = try XCTUnwrap(
            FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.posixPermissions] as? Int
        )
        XCTAssertEqual(permissions & 0o777, 0o600, "凭证文件只许属主读写")

        store.clear()
        XCTAssertNil(store.load())
    }

    /// finger/spi 的回复 → (buvid3, buvid4)；形状照 2026-11-28 的真实返回
    func testBuvidParsing() throws {
        let buvid = try BilibiliDeviceIdentity.buvid(from: Data(#"{"code":0,"data":{"b_3":"b-three","b_4":"b-four"}}"#.utf8))
        XCTAssertEqual(buvid.b3, "b-three")
        XCTAssertEqual(buvid.b4, "b-four")
        XCTAssertThrowsError(try BilibiliDeviceIdentity.buvid(from: Data(#"{"code":-101,"data":null}"#.utf8)))
    }

    /// 激活请求的正文照 BiliSail 的 web_device_context：`{"payload": "<JSON 串>"}`，
    /// 解开后的字段与值一一对应，如实报操作系统、不编造浏览器指纹
    func testActivateBodyMatchesBiliSail() throws {
        let body = try JSONSerialization.jsonObject(with: BilibiliDeviceIdentity.activateBody()) as? [String: Any]
        let payload = try XCTUnwrap(body?["payload"] as? String)
        XCTAssertEqual(body?.count, 1, "正文只有 payload 一个字段")
        let decoded = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any]
        XCTAssertEqual(decoded?["3064"] as? Int, 1)
        XCTAssertEqual(decoded?["39c8"] as? String, "333.1007.fp.risk")
        XCTAssertEqual((decoded?["3c43"] as? [String: Any])?["adca"] as? String, "macos")
        XCTAssertEqual(BilibiliDeviceIdentity.activateURL.host, "api.bilibili.com")
        XCTAssertEqual(BilibiliDeviceIdentity.activateURL.path, "/x/internal/gaia-gateway/ExClimbWuzhi")
    }

    /// 激活接口的真实回复（2026-11-28 不登录实测）：`{"code":0,"message":"OK","ttl":1,"data":{}}`
    func testActivationReply() {
        XCTAssertTrue(BilibiliDeviceIdentity.isActivated(from: Data(#"{"code":0,"message":"OK","ttl":1,"data":{}}"#.utf8)))
        XCTAssertFalse(BilibiliDeviceIdentity.isActivated(from: Data(#"{"code":-352,"message":"风控","data":null}"#.utf8)))
        XCTAssertFalse(BilibiliDeviceIdentity.isActivated(from: Data("not json".utf8)))
    }

    func testAPIURLSortsQuery() {
        let url = BilibiliSession.apiURL(path: BilibiliClient.folderVideosPath, query: ["ps": "20", "pn": "1"])
        XCTAssertEqual(url.host, "api.bilibili.com")
        XCTAssertEqual(url.path, "/x/v3/fav/resource/list")
        XCTAssertEqual(url.query, "pn=1&ps=20", "测试桩按「路径 + 键排序的查询串」回放，生产与桩拼出来要一致")
    }

    func testPollURLCarriesKey() {
        let url = BilibiliQRLogin.pollURL(key: "abc")
        XCTAssertEqual(url.host, "passport.bilibili.com")
        XCTAssertEqual(url.path, "/x/passport-login/web/qrcode/poll")
        XCTAssertEqual(url.query, "qrcode_key=abc")
    }
}
