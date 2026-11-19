@testable import Curator
import XCTest

// MARK: - B 站链接识别与构造纯函数（契约 C2 / BR1.1-BR1.3）

//
// 识别表钉死 host/path 口径与排除项（番剧/直播/非 B 站，AC1.1.2）；
// 构造函数钉死 canonical/player 的 URL 形状（u3 消费面）；
// 时长格式钉死 durationLabel 的呈现口径（FR5.1）。
// 零网络零状态——测试契约 custom：写而不跑，执行收口用户点名/发布门。

final class BilibiliVideoLinkTests: XCTestCase {
    private func bvid(fromDirect raw: String) -> String? {
        URL(string: raw).flatMap { BilibiliVideoLink.bvid(fromDirect: $0) }
    }

    // MARK: 识别表（8）

    func testBVDirectLinkOnWWWHostPreservesCaseAndIgnoresQuery() {
        XCTAssertEqual(
            bvid(fromDirect: "https://www.bilibili.com/video/BV1GJ411x7h7?p=2&vd_source=x"),
            "BV1GJ411x7h7",
            "bvid 原样大小写返回（区分大小写，BR1.3），query 不参与识别"
        )
    }

    func testBVDirectLinkOnMobileAndBareHostToleratesTrailingSlash() {
        XCTAssertEqual(bvid(fromDirect: "https://m.bilibili.com/video/BV1xx411c7mD/"), "BV1xx411c7mD")
        XCTAssertEqual(bvid(fromDirect: "https://bilibili.com/video/BV1xx411c7mD"), "BV1xx411c7mD")
    }

    func testLowercaseBVPrefixIsNotAVideoToken() {
        XCTAssertNil(
            bvid(fromDirect: "https://www.bilibili.com/video/bv1xx411c7md"),
            "BV 前缀严格大写——小写形态不是有效 B 站视频地址，宁可漏判不猜"
        )
    }

    func testAVDirectLinkReturnsAVTokenForm() {
        XCTAssertEqual(bvid(fromDirect: "https://www.bilibili.com/video/av170001"), "av170001")
        XCTAssertEqual(
            bvid(fromDirect: "https://m.bilibili.com/video/AV170001"),
            "av170001",
            "前缀大小写宽容，统一折叠为「av<数字>」待 C3 换 bvid（AC1.1.4）"
        )
    }

    func testB23IsShortLinkAndNotDirectBV() throws {
        let url = try XCTUnwrap(URL(string: "https://b23.tv/abc123"))
        XCTAssertTrue(BilibiliVideoLink.isShortLink(url), "b23.tv 任意路径都是短链（BR1.2 触发条件）")
        XCTAssertNil(
            BilibiliVideoLink.bvid(fromDirect: url),
            "短链形态不可静态解，必须编排期经重定向解析（BR1.2）"
        )
    }

    func testBangumiSSAndEPNotRecognized() {
        XCTAssertNil(bvid(fromDirect: "https://www.bilibili.com/bangumi/play/ss456"), "番剧 ss 不识别（FR1.4/AC1.1.2）")
        XCTAssertNil(bvid(fromDirect: "https://www.bilibili.com/bangumi/play/ep789"), "番剧 ep 不识别（FR1.4/AC1.1.2）")
    }

    func testLiveSubdomainNotRecognized() throws {
        let live = try XCTUnwrap(URL(string: "https://live.bilibili.com/1234567"))
        XCTAssertNil(BilibiliVideoLink.bvid(fromDirect: live), "直播子域不在直链 host 清单（FR1.4）")
        XCTAssertFalse(BilibiliVideoLink.isShortLink(live))
    }

    func testNonBilibiliHostAndNonVideoPathReturnNil() {
        XCTAssertNil(bvid(fromDirect: "https://www.youtube.com/watch?v=x"), "非 B 站")
        XCTAssertNil(bvid(fromDirect: "https://example.com/video/BV1xx411c7mD"), "host 冒名也不认")
        XCTAssertNil(bvid(fromDirect: "https://www.bilibili.com/read/cv12345"), "专栏路径非 /video")
        XCTAssertNil(bvid(fromDirect: "https://www.bilibili.com/video/"), "/video/ 后无 token")
    }

    // MARK: canonical / playerURL 构造（3）

    func testCanonicalURLPinsWWWHostAndPreservesBvidCase() {
        XCTAssertEqual(
            BilibiliVideoLink.canonicalURL(bvid: "BV1GJ411x7h7").absoluteString,
            "https://www.bilibili.com/video/BV1GJ411x7h7",
            "canonical = https://www.bilibili.com/video/<bvid>（BR1.3/AC1.1.1）"
        )
    }

    func testPlayerURLPinsQuerySetAndOrder() {
        XCTAssertEqual(
            BilibiliVideoLink.playerURL(bvid: "BV1GJ411x7h7").absoluteString,
            "https://player.bilibili.com/player.html?bvid=BV1GJ411x7h7&autoplay=1&danmaku=0&high_quality=1",
            "契约 C2 钉死的参数集与顺序（u3 点击播放时现场构造）"
        )
    }

    func testConstructionDoesNotConvertAVToken() {
        // 文档性断言（AC1.1.4）：av 形态必须先经 C3 换出权威 bvid 再构造 canonical——
        // 函数本身不做换算，u1 编排保证传入的是响应 bvid（BR1.3「不自行拼接直链里的 bvid」）
        XCTAssertEqual(
            BilibiliVideoLink.canonicalURL(bvid: "av170001").absoluteString,
            "https://www.bilibili.com/video/av170001"
        )
    }

    // MARK: durationLabel 时长格式（3，FR5.1 呈现层口径）

    func testDurationLabelFormatsMMSS() {
        var item = WikiItem(id: "a1b2c3d4", title: "t", type: .videoLink)
        item.duration = 65
        XCTAssertEqual(item.durationLabel, "01:05", "分钟补零")
        item.duration = 3599
        XCTAssertEqual(item.durationLabel, "59:59", "不足一小时始终 mm:ss（边界 3599；5999 属超一小时，见下例 h:mm:ss 口径）")
    }

    func testDurationLabelFormatsHMMSS() {
        var item = WikiItem(id: "a1b2c3d4", title: "t", type: .videoLink)
        item.duration = 3671
        XCTAssertEqual(item.durationLabel, "1:01:11", "小时不补零（B 站惯例）")
    }

    func testDurationLabelNilWithoutPositiveDuration() {
        var item = WikiItem(id: "a1b2c3d4", title: "t", type: .videoLink)
        XCTAssertNil(item.durationLabel, "缺省 nil=「无此信息」，渲染层不得猜（契约 C1）")
        item.duration = 0
        XCTAssertNil(item.durationLabel, "非正时长不格式化（entities：durationSeconds >0）")
    }
}
