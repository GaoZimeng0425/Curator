@testable import Curator
import SwiftUI
import XCTest

// MARK: - 内嵌播放器契约（US4.1/US4.2；FR4.1-4.5；PR4.1-4.8 / AC4.1.x / AC4.2.x / NFR-S1·S2）

//
// 三纯函数值驱动直钉（评审 Minor-2 样本面 / Major-3 可测化矩阵），零网络零 WebView；
// WebView 行为（导航代理接线 / dismantle 停载 / 超时计时）属眼验面（用户检查点），
// 不做 UI 测试。测试契约 custom：写而不跑，执行收口用户点名 / build.sh 发布门。

@MainActor final class InlinePlayerTests: XCTestCase {
    // MARK: videoSupport 三态判定七类（PR4.7 / 契约 C2 回签版）

    func testVideoSupport_BVDirectLink_IsPlayable() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://www.bilibili.com/video/BV1GJ411x7h7?p=2"),
            .playable(bvid: "BV1GJ411x7h7"),
            "BV 直链（www、带 query）→ 可播，bvid 原样大小写（AC4.1.1）"
        )
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://m.bilibili.com/video/BV1xx411c7mD/"),
            .playable(bvid: "BV1xx411c7mD"),
            "m.bilibili.com 直链（带尾斜杠）→ 可播"
        )
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://bilibili.com/video/BV1GJ411x7h7"),
            .playable(bvid: "BV1GJ411x7h7"),
            "裸 host（bilibili.com 无 www）→ 可播"
        )
    }

    func testVideoSupport_AVForm_IsDegraded() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://www.bilibili.com/video/av170001"),
            .degraded,
            "av 形态无编排期换 bvid，站内播放必坏参数 → 退化「在 B 站打开」（C2 回签；AC4.2.1 偏差在案）"
        )
    }

    func testVideoSupport_B23ShortLink_IsDegraded() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://b23.tv/abc123"),
            .degraded,
            "b23 短链需重定向解析，播放路径纯静态不出网 → 退化（AC4.2.2）"
        )
    }

    func testVideoSupport_BangumiSS_IsHidden() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://www.bilibili.com/bangumi/play/ss456"),
            .hidden,
            "番剧 ss 无播放器编排 → 不呈现播放区（FR1.4 排除项同源）"
        )
    }

    func testVideoSupport_Live_IsHidden() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://live.bilibili.com/1234567"),
            .hidden,
            "live 子域不在直链 host 清单 → 不呈现播放区（FR1.4）"
        )
    }

    func testVideoSupport_NonBilibili_IsHidden() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: "https://www.youtube.com/watch?v=x"),
            .hidden,
            "非 B 站条目播放区整体不呈现（US4.1 范围外）"
        )
    }

    func testVideoSupport_NilURL_IsHidden() {
        XCTAssertEqual(
            VideoPlaybackLogic.videoSupport(from: nil),
            .hidden,
            "手录条目无 url → 不呈现播放区（W1 判定表末行）"
        )
    }

    // MARK: allowsMainFrameNavigation 五轴矩阵（PR4.2 / NFR-S1 / NFR-S2，评审 Major-3 可测化）

    func testNavigation_FirstLoad_AlwaysAllowed() {
        XCTAssertTrue(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: true, isLinkActivation: false, host: nil),
            "首载（自己发起的 player.html load）无条件放行——含 host 缺失等极端入参"
        )
        XCTAssertTrue(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: true, isLinkActivation: false, host: "evil.example.com"),
            "首载轴不参与域判定（W1：首载 allow 是独立分支）"
        )
    }

    func testNavigation_ExternalLinkActivation_Blocked() {
        XCTAssertFalse(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: true, host: "example.com"),
            "首载后站外 link-activation → false（调用方 cancel + 交系统浏览器，NFR-S2）"
        )
    }

    func testNavigation_BilibiliRedirectReload_Allowed() {
        XCTAssertTrue(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: false, host: "player.bilibili.com"),
            "*.bilibili.com 非 link-activation（重定向续载，player.html 实测 200 零重定向——条件性预案）→ 放行"
        )
    }

    func testNavigation_NonBilibiliNonLinkActivation_Blocked() {
        XCTAssertFalse(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: false, host: "cdn.example.net"),
            "非 bilibili 域非 link-activation（服务端跳转外域）→ 拦死（无用户手势语义，不交浏览器）"
        )
    }

    func testNavigation_InStationLinkActivation_Allowed() {
        XCTAssertTrue(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: true, host: "www.bilibili.com"),
            "站内跳转放宽（C2 回签 2026-11-19）：*.bilibili.com link-activation（点赞/弹幕开关等站内交互）→ 放行"
        )
        XCTAssertFalse(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: true, host: "b23.tv"),
            "b23.tv 不在 *.bilibili.com 域内——站外短链跳转照旧交系统浏览器"
        )
        XCTAssertFalse(
            VideoPlaybackLogic.allowsMainFrameNavigation(isFirstLoad: false, isLinkActivation: false, host: nil),
            "host 缺失按站外处理（fail closed）"
        )
    }

    // MARK: shouldBecomeUnavailable 四输入（PR4.4：unavailable 仅自 playing）

    func testShouldBecomeUnavailable_FourInputs() {
        XCTAssertTrue(
            VideoPlaybackLogic.shouldBecomeUnavailable(outcome: .didFail),
            "didFail（didFailProvisional/didFail）→ 转 unavailable"
        )
        XCTAssertTrue(
            VideoPlaybackLogic.shouldBecomeUnavailable(outcome: .timeout),
            "timeout（10s 无 didCommit，A3 初始阈值）→ 转 unavailable"
        )
        XCTAssertTrue(
            VideoPlaybackLogic.shouldBecomeUnavailable(outcome: .httpRejected),
            "httpRejected（200 拒绝页信号，通道已钉——A3 构造期校准信号集）→ 转 unavailable"
        )
        XCTAssertFalse(
            VideoPlaybackLogic.shouldBecomeUnavailable(outcome: .normal),
            "normal（didCommit）→ 保持 playing，永不转 unavailable"
        )
    }

    // MARK: token 存在性（FR4 家族样式 token；数值精确钉 / 引用存在性——编译期口径）

    func testPlaybackTokens_PinnedValues() {
        // 数值 token 精确钉（M2 状态A：44pt 触达 / scale 1.06 / 16:9 / 10s 初始阈值）
        XCTAssertEqual(Design.Metrics.playButtonSize, 44)
        XCTAssertEqual(Design.Metrics.playIconScale, 1.06)
        XCTAssertEqual(Design.Metrics.playAreaAspect, 16.0 / 9.0, accuracy: 0.0001)
        XCTAssertEqual(VideoPlaybackLogic.commitTimeout, 10)
        // Color/Font 不暴露分量，钉引用存在性（编译期）+ 黑 scrim 白前景不混淆底线（同 u2 token 测试口径）
        _ = Design.Palette.playButtonScrim
        _ = Design.Palette.playButtonForeground
        _ = Design.Palette.unavailableScrim
        _ = Design.Font.unavailableText
        _ = Design.Motion.playButtonHover
    }
}
