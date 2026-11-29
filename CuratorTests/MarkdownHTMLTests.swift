@testable import Curator
import WebKit
import XCTest

// MARK: - 正文 HTML 渲染口径（MarkdownBodyView 的转换与导航裁决）

/// README 混写原生 HTML：锁住「原样透传 + 脚本类标签转义 + 相对路径按仓库补全 + 导航只交浏览器」，
/// 外加真 WebView 量高——内容 JS 关闭时，应用注入的量高脚本仍须回报高度。
final class MarkdownHTMLTests: XCTestCase {
    func testRawHTMLPassesThroughAlongsideGFMTable() {
        let html = MarkdownHTML.fragment(from: """
        <p align="center"><img src="logo.png" width="128" alt="Logo"></p>

        | 名称 | 说明 |
        | --- | --- |
        | a | **b** |
        """)
        XCTAssertTrue(html.contains(#"<p align="center"><img src="logo.png" width="128" alt="Logo"></p>"#), "README 原生 HTML 原样透传")
        XCTAssertTrue(html.contains("<th>名称</th>"), "GFM 表格成表")
        XCTAssertTrue(html.contains("<td><strong>b</strong></td>"))
    }

    func testTagFilterNeutralizesScriptAndIframe() {
        let html = MarkdownHTML.fragment(from: "<script>alert(1)</script>\n\n<iframe src=\"https://example.com\"></iframe>")
        XCTAssertFalse(html.contains("<script"), "tagfilter 转义脚本标签")
        XCTAssertFalse(html.contains("<iframe"))
        XCTAssertTrue(html.contains("&lt;script>"))
    }

    func testFencedCodeEscapesMarkupAndKeepsLanguage() {
        let html = MarkdownHTML.fragment(from: "```swift\nlet tag = \"<b>\"\n```")
        XCTAssertTrue(html.contains(#"<pre><code class="language-swift">"#))
        XCTAssertTrue(html.contains("&lt;b&gt;"), "代码块里的标签按文本转义")
    }

    func testDocumentLocksScriptsDownAndThemesFromDesignTokens() {
        let document = MarkdownHTML.document(body: "<p>正文</p>")
        XCTAssertTrue(document.contains("default-src 'none'"))
        XCTAssertFalse(document.contains("script-src"), "不放行任何脚本源")
        XCTAssertTrue(document.contains(#"<article id="curator-body"><p>正文</p></article>"#))
        // 2026-11-28 用户裁决去掉写死的琥珀：正文里的强调色 = 系统强调色在浅 / 深外观下的快照
        func rgba(_ hex: UInt32) -> String {
            "rgba(\((hex >> 16) & 0xFF), \((hex >> 8) & 0xFF), \(hex & 0xFF), 1)"
        }
        let accent = Design.Palette.PairValues.accent
        XCTAssertTrue(MarkdownHTML.theme.contains("--accent: \(rgba(accent.light))"), "浅色强调色 = 系统强调色（浅色）")
        XCTAssertTrue(MarkdownHTML.theme.contains("--accent: \(rgba(accent.dark))"), "深色强调色 = 系统强调色（深色）")
        XCTAssertTrue(MarkdownHTML.theme.contains("@media (prefers-color-scheme: dark)"), "正文跟随系统明暗")
        // 2026-11-26 升级契约（requirements §5.0 P3，用户拍板）：正文 13 → 15、行高 1.6 → 1.7
        XCTAssertTrue(MarkdownHTML.theme.contains("font-size: 15px; line-height: 1.7"), "正文 15pt / 行高 1.7")
        XCTAssertTrue(MarkdownHTML.theme.contains("margin-left: -14px"), "引用块竖线悬挂，引用文字与正文同一左边缘")
    }

    func testGitHubItemsResolveAgainstRawHEADOthersAgainstThemselves() {
        XCTAssertEqual(
            MarkdownHTML.baseURL(for: "https://github.com/Dufu1991/foldgit/tree/main/docs")?.absoluteString,
            "https://raw.githubusercontent.com/dufu1991/foldgit/HEAD/",
            "深路径归一到仓库根，资源取默认分支"
        )
        XCTAssertEqual(MarkdownHTML.baseURL(for: "https://example.com/post/1")?.absoluteString, "https://example.com/post/1")
        XCTAssertNil(MarkdownHTML.baseURL(for: nil))
        XCTAssertNil(MarkdownHTML.baseURL(for: "notes/local.md"), "非 http(s) 不作基准")
    }

    func testRootRelativePathsAnchorAtRepositoryRoot() {
        let base = MarkdownHTML.baseURL(for: "https://github.com/o/r")
        let html = MarkdownHTML.fragment(
            from: "![架构](/docs/arch.png)\n\n<img src='/assets/logo.svg'> [镜像](//cdn.example.com/x.png)",
            base: base
        )
        XCTAssertTrue(html.contains(#"src="https://raw.githubusercontent.com/o/r/HEAD/docs/arch.png""#))
        XCTAssertTrue(html.contains("src='https://raw.githubusercontent.com/o/r/HEAD/assets/logo.svg'"))
        XCTAssertTrue(html.contains(#"href="//cdn.example.com/x.png""#), "协议相对地址不动")

        let article = MarkdownHTML.fragment(from: "![x](/a.png)", base: URL(string: "https://example.com/post"))
        XCTAssertTrue(article.contains(#"src="/a.png""#), "非 GitHub 条目交 WebKit 按原站解析")
    }

    func testNavigationAllowsOnlyOwnLoadAndSendsLinksToBrowser() throws {
        let base = MarkdownHTML.baseURL(for: "https://github.com/o/r")
        func decide(_ target: String, link: Bool = true, pending: Bool = false) -> MarkdownHTML.NavigationDecision {
            MarkdownHTML.navigationDecision(
                url: URL(string: target, relativeTo: base)?.absoluteURL,
                isLinkActivation: link,
                isPendingDocumentLoad: pending,
                documentURL: base,
                base: base
            )
        }
        // 自己发起的首载放行；此后的非点击导航（元刷新/表单）一律拦下
        XCTAssertEqual(decide("https://raw.githubusercontent.com/o/r/HEAD/", link: false, pending: true), .allow)
        XCTAssertEqual(decide("https://evil.example/", link: false), .cancel)
        // 相对链接回到 github.com 渲染页；外链原样；写死的其它 raw 链接不改写
        XCTAssertEqual(
            decide("README.zh-CN.md"),
            try .openExternally(XCTUnwrap(URL(string: "https://github.com/o/r/blob/HEAD/README.zh-CN.md")))
        )
        XCTAssertEqual(decide("https://foldgit.com"), try .openExternally(XCTUnwrap(URL(string: "https://foldgit.com"))))
        XCTAssertEqual(
            decide("https://raw.githubusercontent.com/x/y/main/install.sh"),
            try .openExternally(XCTUnwrap(URL(string: "https://raw.githubusercontent.com/x/y/main/install.sh")))
        )
        // 页内锚点（正文自身不滚动）与非 web 协议不外抛
        XCTAssertEqual(decide("#install"), .cancel)
        XCTAssertEqual(decide("javascript:alert(1)"), .cancel)
    }

    @MainActor
    func testWebViewReportsContentHeightWithContentJavaScriptOff() async {
        let short = await reportedHeight(for: "一段")
        let long = await reportedHeight(for: (1 ... 12).map { "第 \($0) 段" }.joined(separator: "\n\n"))
        XCTAssertGreaterThan(short, 0)
        XCTAssertGreaterThan(long, short * 4, "高度随内容撑开")
    }

    /// 复用池契约：回池再借出后，量高只回报给新协调器，旧协调器断开后收不到任何回调
    @MainActor
    func testRecycledWebViewReportsOnlyToNewCoordinator() async {
        let pool = MarkdownWebViewPool()
        let first = MarkdownWebCoordinator()
        let webView = pool.dequeue(coordinator: first)
        var firstCalls = 0
        first.onHeightChange = { _ in firstCalls += 1 }
        pool.recycle(webView)

        let second = MarkdownWebCoordinator()
        XCTAssertTrue(pool.dequeue(coordinator: second) === webView, "回池实例被复用，不新建")
        let height = await reportedHeight(for: "复用后的一段", coordinator: second, webView: webView)
        XCTAssertGreaterThan(height, 0)
        XCTAssertEqual(firstCalls, 0, "已断开的旧协调器不再收到量高")
    }

    @MainActor
    private func reportedHeight(for markdown: String) async -> CGFloat {
        let coordinator = MarkdownWebCoordinator()
        let webView = MarkdownBodyWebView.make()
        webView.attach(coordinator)
        return await reportedHeight(for: markdown, coordinator: coordinator, webView: webView)
    }

    @MainActor
    private func reportedHeight(
        for markdown: String,
        coordinator: MarkdownWebCoordinator,
        webView: MarkdownBodyWebView
    ) async -> CGFloat {
        webView.frame = NSRect(x: 0, y: 0, width: 480, height: 1)
        let reported = expectation(description: "量高回报")
        var height: CGFloat?
        coordinator.onHeightChange = { value in
            if height == nil {
                reported.fulfill()
            }
            height = value
        }
        coordinator.load(markdown: markdown, baseURL: nil, into: webView)
        await fulfillment(of: [reported], timeout: 20)
        return height ?? 0
    }
}
