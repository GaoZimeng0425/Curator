@testable import Curator
import XCTest

// MARK: - 原文查看器导航裁决（OriginalPageLogic 纯函数直钉，2026-11-20）

/// 矩阵口径：首载无条件放行（本视图自己发起的 load）；
/// 同域（含子域等价）续行；跨域用户手势（link-activation）一律拦下交系统浏览器；
/// 跨域非点击（http→https / 短链解析等重定向链）放行——否则正常站点跳转链全断。
final class OriginalPageTests: XCTestCase {
    private let base = "mp.weixin.qq.com"

    func testFirstLoadIsAlwaysAllowed() {
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: true, isLinkActivation: false, host: "anything.example.com", baseHost: base
            ),
            "首载（本视图发起）无条件放行"
        )
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: true, isLinkActivation: false, host: nil, baseHost: base
            )
        )
    }

    func testSameHostNavigationsContinueInPlace() {
        // 同域点击（站内跳转）在 WebView 内续行
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: true, host: base, baseHost: base
            )
        )
        // 子域等价：www 与裸域、任意子域互认同域
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: true, host: "www.example.com", baseHost: "example.com"
            )
        )
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: true, host: "EXAMPLE.com", baseHost: "sub.example.com"
            ),
            "大小写不敏感，双向子域等价"
        )
        // 同域重定向同样续行
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: false, host: base, baseHost: base
            )
        )
    }

    func testCrossHostLinkActivationGoesToSystemBrowser() {
        // 跨域点击 → 拦（调用方 cancel + onOpenExternal 交系统浏览器）
        XCTAssertFalse(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: true, host: "github.com", baseHost: base
            )
        )
        // 空Host 的点击同拦（宁可交浏览器也不放行未知目的地）
        XCTAssertFalse(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: true, host: nil, baseHost: base
            )
        )
    }

    func testCrossHostRedirectsAreAllowed() {
        // 跨域非点击（重定向链：http→https、短链解析）→ 放行
        XCTAssertTrue(
            OriginalPageLogic.allowsMainFrameNavigation(
                isFirstLoad: false, isLinkActivation: false, host: "t.cn", baseHost: base
            )
        )
    }

    func testIsSameHostRejectsSuffixLookalikesAndEmpty() {
        // 后缀撞脸不算同域（evil-weixin.com vs weixin.com）
        XCTAssertFalse(OriginalPageLogic.isSameHost("evil-weixin.qq.com", "weixin.qq.com"))
        XCTAssertFalse(OriginalPageLogic.isSameHost("notmp.weixin.qq.com.example.net", base))
        XCTAssertFalse(OriginalPageLogic.isSameHost(nil, base))
        XCTAssertFalse(OriginalPageLogic.isSameHost("", base))
        XCTAssertFalse(OriginalPageLogic.isSameHost(nil, nil))
    }

    // MARK: 加载状态（2026-12-26：先骨架，页面出来后转圈，一点没拿到才算失败）

    func testFirstLoadFailureIsReportedInsteadOfWaitingForever() {
        XCTAssertEqual(OriginalPagePhase.waiting.afterStart, .waiting)
        XCTAssertEqual(OriginalPagePhase.waiting.afterFailure, .failed)
        XCTAssertEqual(OriginalPagePhase.failed.afterStart, .waiting, "重试回到骨架")
    }

    func testPageAlreadyShownStaysThroughLaterLoads() {
        XCTAssertEqual(OriginalPagePhase.ready.afterStart, .arriving, "站内点链接：旧页面留着，角上转圈")
        XCTAssertEqual(OriginalPagePhase.arriving.afterFailure, .ready)
        XCTAssertEqual(OriginalPagePhase.ready.afterFailure, .ready)
    }
}
