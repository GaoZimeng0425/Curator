@testable import Curator
import WebKit
import XCTest

/// 正文图点开大图：真 WebView 里点一下（内容 JS 关着），看应用收到什么。图片地址用 .invalid，不联网
@MainActor
final class MarkdownBodyImagesTests: XCTestCase {
    private let readme = """
    # 项目

    <a href="https://ci.example/run"><img src="https://img.invalid/badge.png" width="90" height="20"></a>

    ## 安装

    <a href="docs/demo.md"><img src="https://img.invalid/a.png" width="200" height="100" alt="安装过程"></a>

    <img src="https://img.invalid/b.png" width="300" height="150" alt="b.png">
    """

    // MARK: 点图

    func testClickingAnImageReportsItAndTheWholeList() async throws {
        let page = MarkdownPage(readme, source: "https://github.com/o/r")
        await page.waitForImages(2)
        await page.click(image: 2)
        let click = try XCTUnwrap(page.clicks.first)
        XCTAssertEqual(click.clicked.url.absoluteString, "https://img.invalid/b.png", "点的是哪张就报哪张")
        XCTAssertEqual(click.all.map(\.url.lastPathComponent), ["a.png", "b.png"], "按出现顺序，徽章不算")
        XCTAssertEqual(click.all.map(\.caption), ["安装过程", "安装"], "alt 只是文件名的用上方最近的标题")
        XCTAssertEqual(click.clicked.displaySize, CGSize(width: 300, height: 150))
    }

    func testLinkedImageZoomsFirstAndKeepsTheSameLink() async throws {
        let page = MarkdownPage(readme, source: "https://github.com/o/r")
        await page.waitForImages(2)
        await page.click(image: 1)
        let click = try XCTUnwrap(page.clicks.first)
        XCTAssertEqual(click.clicked.link?.absoluteString, "https://github.com/o/r/blob/HEAD/docs/demo.md")
        XCTAssertEqual(page.openedLinks, [], "先放大，不直接打开")

        // 对照：同一个链接不套图、直接点，打开的是同一个地址
        let plain = MarkdownPage("[文字](docs/demo.md)", source: "https://github.com/o/r")
        await plain.waitForImages(0)
        await plain.run("document.querySelector('a').click()")
        await plain.wait { !plain.openedLinks.isEmpty }
        XCTAssertEqual(plain.openedLinks, [click.clicked.link])
    }

    func testBadgeStillOpensItsLink() async {
        let page = MarkdownPage(readme, source: "https://github.com/o/r")
        await page.waitForImages(2)
        await page.click(image: 0)
        XCTAssertEqual(page.openedLinks.map(\.?.absoluteString), ["https://ci.example/run"])
        XCTAssertTrue(page.clicks.isEmpty)
    }

    func testSmallerThan48OnEitherSideIsNotAnImage() async {
        let sizes = [(48, 48), (47, 200), (200, 47), (49, 60)]
        let html = sizes.enumerated().map { index, size in
            "<img src=\"https://img.invalid/\(index).png\" width=\"\(size.0)\" height=\"\(size.1)\">"
        }
        let page = MarkdownPage(html.joined(separator: "\n\n"))
        await page.waitForImages(2)
        let names = await page.coordinator.images().map(\.image.url.lastPathComponent)
        XCTAssertEqual(names, ["0.png", "3.png"])
    }

    func testZoomCursorOnlyOnImagesThatZoom() async {
        let page = MarkdownPage(readme)
        await page.waitForImages(2)
        let cursors = await page.run("""
        [...document.images].map((img) => {
          img.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }));
          return img.style.cursor;
        })
        """) as? [String]
        XCTAssertEqual(cursors, ["", "zoom-in", "zoom-in"])
    }

    // MARK: 大图开着时

    func testOriginalIsHiddenWhileTheViewerShowsIt() async {
        let page = MarkdownPage(readme)
        await page.waitForImages(2)
        let visibility = "[...document.images].map((img) => getComputedStyle(img).visibility)"
        page.coordinator.presentViewer(hiding: 1)
        var shown = await page.run(visibility) as? [String]
        XCTAssertEqual(shown, ["visible", "hidden", "visible"])
        page.coordinator.presentViewer(hiding: 2)
        shown = await page.run(visibility) as? [String]
        XCTAssertEqual(shown, ["visible", "visible", "hidden"], "翻页后上一张露出来")
        page.coordinator.dismissViewer()
        shown = await page.run(visibility) as? [String]
        XCTAssertEqual(shown, ["visible", "visible", "visible"])
    }

    // MARK: 复用与安全

    func testReusedWebViewNeverReportsThePreviousItem() async {
        let pool = MarkdownWebViewPool()
        let first = MarkdownPage(#"<img src="https://img.invalid/old.png" width="200" height="100">"#, pool: pool)
        await first.waitForImages(1)
        pool.recycle(first.webView)
        let stale = await first.coordinator.images()
        XCTAssertEqual(stale, [], "回池之后上一条问不到任何图")

        let second = MarkdownPage(#"<img src="https://img.invalid/new.png" width="200" height="100">"#, pool: pool)
        XCTAssertTrue(second.webView === first.webView, "用的是同一只 WebView")
        let early = await second.coordinator.images().map(\.image.url.lastPathComponent)
        XCTAssertFalse(early.contains("old.png"), "新内容还没上来时，不把旧图报给新条目")
        await second.waitForImages(1)
        await second.click(image: 0)
        XCTAssertEqual(second.clicks.first?.all.map(\.url.lastPathComponent), ["new.png"])
        XCTAssertTrue(first.clicks.isEmpty)
    }

    func testPageScriptsStayOff() async {
        let page = MarkdownPage("""
        <img src="https://img.invalid/a.png" width="200" height="100" onclick="document.title = 'ran'">
        """)
        await page.waitForImages(1)
        await page.click(image: 0)
        XCTAssertEqual(page.clicks.count, 1, "应用自己的脚本照常跑")
        let title = await page.run("document.title") as? String
        XCTAssertEqual(title, "", "README 里写的脚本一行不跑")
    }

    func testOnlyWebAddressesAreAccepted() {
        func entry(_ number: Int, _ src: String, href: String = "") -> [String: Any] {
            [
                "number": number, "src": src, "alt": "图", "heading": "", "href": href,
                "x": 0, "y": 0, "width": 200, "height": 100,
            ]
        }
        let entries = [
            entry(0, "https://a.example/0.png", href: "javascript:alert(1)"),
            entry(1, "javascript:alert(1)"),
            entry(2, "file:///etc/passwd"),
            entry(3, "data:image/png;base64,AAAA"),
            entry(4, "http://a.example/4.png", href: "file:///Applications"),
            entry(5, "https://"),
            entry(6, "https://a.example/6.png", href: "https://a.example/page"),
        ]
        let images = MarkdownBodyImages.images(from: entries, documentURL: nil, base: nil).map(\.image)
        XCTAssertEqual(images.map(\.url.absoluteString), [
            "https://a.example/0.png", "http://a.example/4.png", "https://a.example/6.png",
        ])
        XCTAssertEqual(images.map(\.link?.absoluteString), [nil, nil, "https://a.example/page"])

        XCTAssertNil(
            MarkdownBodyImages.click(from: ["number": 2, "images": entries], documentURL: nil, base: nil),
            "点中的那张地址不合格，整条作废"
        )
        XCTAssertNil(MarkdownBodyImages.click(from: "乱写的", documentURL: nil, base: nil))
    }
}
