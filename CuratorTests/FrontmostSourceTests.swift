@testable import Curator
import XCTest

// MARK: - 前台浏览器读取纯逻辑（bundleID 分类 / 标题清洗 / AppleScript 源串）

// 测试契约 custom：写而不跑（AGENTS.md 测试纪律）。AX/NSWorkspace 交互面
// 需要真机真浏览器，不在单测范围——这里钉的是可纯判定的分类与字符串逻辑。

final class FrontmostSourceTests: XCTestCase {
    // MARK: 浏览器分类

    func testBrowserClassification() {
        // Safari 家族按前缀承认（正式版 + Technology Preview）
        XCTAssertTrue(FrontmostLogic.isBrowser("com.apple.Safari"))
        XCTAssertTrue(FrontmostLogic.isBrowser("com.apple.SafariTechnologyPreview"))
        // Chromium / Gecko / WebKit 第三方家系按名单承认
        XCTAssertTrue(FrontmostLogic.isBrowser("com.google.Chrome"))
        XCTAssertTrue(FrontmostLogic.isBrowser("company.thebrowser.Browser")) // Arc
        XCTAssertTrue(FrontmostLogic.isBrowser("company.thebrowser.dia")) // Dia
        XCTAssertTrue(FrontmostLogic.isBrowser("org.mozilla.firefox"))
        XCTAssertTrue(FrontmostLogic.isBrowser("com.kagi.kagimacOS"))
        XCTAssertTrue(FrontmostLogic.isBrowser("com.openai.atlas"))
        // 非浏览器不认：Finder / 终端 / 本应用自己
        XCTAssertFalse(FrontmostLogic.isBrowser("com.apple.finder"))
        XCTAssertFalse(FrontmostLogic.isBrowser("com.apple.Terminal"))
        XCTAssertFalse(FrontmostLogic.isBrowser("dev.curator.Curator"))
    }

    // MARK: AppleScript 兜底源串

    func testAppleScriptSourceVariants() {
        // Safari 家族：front document 口径
        XCTAssertEqual(
            FrontmostLogic.appleScriptSource(for: "com.apple.Safari"),
            "tell application id \"com.apple.Safari\" to return {URL, name} of front document"
        )
        XCTAssertEqual(
            FrontmostLogic.appleScriptSource(for: "com.apple.SafariTechnologyPreview"),
            "tell application id \"com.apple.SafariTechnologyPreview\" to return {URL, name} of front document"
        )
        // Chromium 可脚本家系：active tab 口径
        XCTAssertEqual(
            FrontmostLogic.appleScriptSource(for: "com.google.Chrome"),
            "tell application id \"com.google.Chrome\" to return {URL, title} of active tab of front window"
        )
        XCTAssertEqual(
            FrontmostLogic.appleScriptSource(for: "company.thebrowser.Browser"),
            "tell application id \"company.thebrowser.Browser\" to return {URL, title} of active tab of front window"
        )
        // Dia：2026-11-21 本机实测响应同款 Chromium 接口
        XCTAssertEqual(
            FrontmostLogic.appleScriptSource(for: "company.thebrowser.dia"),
            "tell application id \"company.thebrowser.dia\" to return {URL, title} of active tab of front window"
        )
        // Firefox 不响应此类 AppleScript：无兜底（只能靠 AX 主路）
        XCTAssertNil(FrontmostLogic.appleScriptSource(for: "org.mozilla.firefox"))
        XCTAssertNil(FrontmostLogic.appleScriptSource(for: "com.apple.finder"))
    }

    // MARK: 窗口标题清洗

    func testCleanBrowserTitleStripsAppNameSuffix() {
        XCTAssertEqual(
            FrontmostLogic.cleanBrowserTitle("置身事内 - 读书笔记 - Google Chrome", appName: "Google Chrome"),
            "置身事内 - 读书笔记"
        )
        XCTAssertEqual(
            FrontmostLogic.cleanBrowserTitle("某页面 — Arc", appName: "Arc"),
            "某页面"
        )
        // appName 兜底正则：Firefox 没进 chromiumScriptable 但窗口标题同型
        XCTAssertEqual(
            FrontmostLogic.cleanBrowserTitle("Hello — Mozilla Firefox", appName: "Firefox"),
            "Hello"
        )
        // 无后缀原样保留（只做首尾空白清理）
        XCTAssertEqual(
            FrontmostLogic.cleanBrowserTitle("  纯标题 ", appName: "Google Chrome"),
            "纯标题"
        )
    }
}
