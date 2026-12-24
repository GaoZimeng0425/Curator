import AppKit
@testable import Curator
import XCTest

/// 一条详情里的封面与正文图凑成同一组：点封面 / 点正文图打开什么、收回到哪儿
@MainActor
final class DetailImageGalleryTests: XCTestCase {
    private var window: NSWindow!
    private var content: NSView!

    override func setUp() async throws {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        content = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700))
        window.contentView = content
    }

    private let body = """
    <img src="https://img.invalid/cover.png" width="200" height="100">

    <img src="https://img.invalid/a.png" width="200" height="100">
    """

    func testClickingTheCoverOpensTheOriginalFollowedByBodyImages() async throws {
        let (gallery, page) = try await detail()
        let loader = StubLoader(failures: 0)
        let viewer = ImageViewerCenter(loader: loader)
        gallery.openCover(in: viewer) { _ in }
        let model = try XCTUnwrap(viewer.model)
        XCTAssertEqual(model.current.place, .cover)
        XCTAssertEqual(model.frame(ofPage: 0), CGRect(x: 700, y: 100, width: 200, height: 100), "从封面所在的位置起")
        model.arrive()
        await page.wait { model.images.count == 2 }
        XCTAssertEqual(model.images.map(\.url.lastPathComponent), ["cover.png", "a.png"], "正文里和封面同一地址的不重复算")
        await page.wait { loader.requests.count >= 2 }
        XCTAssertEqual(loader.requests.first?.absoluteString, "https://img.invalid/cover.png", "取的是原图地址")
        await page.wait { model.picture(0)?.size == StubLoader.originalSize }
        XCTAssertTrue(gallery.concealsCover, "大图停在封面上时原位藏起来")
    }

    func testClickingABodyImageShowsItFirstAndReturnsToIt() async throws {
        let (gallery, page) = try await detail()
        let viewer = ImageViewerCenter(loader: StubLoader(failures: 0))
        page.coordinator.onOpenImage = { clicked, all in
            gallery.openBody(clicked, among: all, in: viewer) { _ in }
        }
        await page.run("document.images[1].click()")
        await page.wait { viewer.model != nil }
        let model = try XCTUnwrap(viewer.model)
        XCTAssertEqual(model.current.url.lastPathComponent, "a.png", "点的是哪张就先显示哪张")
        XCTAssertEqual(model.counter, "2 / 2")
        model.arrive()
        XCTAssertEqual(model.frame(ofPage: 1), CGRect(x: 0, y: 100, width: 1000, height: 500), "放大到适合窗口")
        model.close()
        // 正文贴着窗口左上角，窗口坐标是左下角原点
        let home = try XCTUnwrap(gallery.frameInWindow(of: .body(1)))
        XCTAssertEqual(home.size, CGSize(width: 200, height: 100))
        XCTAssertEqual(
            model.frame(ofPage: 1),
            CGRect(x: home.minX, y: 700 - home.maxY, width: 200, height: 100),
            "收回到正文里那张图的位置"
        )
    }

    /// 封面单击就开，手快成了双击时第二下落在大图上；封面靠边，那一点在放大后的图外面
    func testDoubleClickingTheCoverLeavesTheViewerOpen() async throws {
        let (gallery, _) = try await detail()
        gallery.coverView?.frame = NSRect(x: 700, y: 620, width: 200, height: 60)
        let viewer = ImageViewerCenter(loader: StubLoader(failures: 0))
        gallery.openCover(in: viewer) { _ in }
        let model = try XCTUnwrap(viewer.model)
        model.arrive()
        let point = NSPoint(x: 800, y: 650)
        XCTAssertFalse(model.frame(ofPage: 0).contains(CGPoint(x: 800, y: 50)), "前提：这一点在图外面")
        try window.clickViewer(at: point, count: 2)
        XCTAssertTrue(model.isOpen)
        XCTAssertEqual(model.zoom, .fit)
    }

    /// 正文图要先截图再开，双击的两下可能都落在正文里
    func testDoubleClickingABodyImageOpensOnce() async throws {
        let (gallery, page) = try await detail()
        let viewer = ImageViewerCenter(loader: StubLoader(failures: 0))
        var clicks = 0
        page.coordinator.onOpenImage = { clicked, all in
            clicks += 1
            gallery.openBody(clicked, among: all, in: viewer) { _ in }
        }
        await page.run("(document.images[1].click(), document.images[1].click())")
        await page.wait { clicks == 2 && viewer.model != nil }
        let model = try XCTUnwrap(viewer.model)
        model.arrive()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(viewer.model === model, "第二下不会再开一个")
        XCTAssertTrue(model.isOpen)
    }

    func testCoverScrolledOutOfViewHasNowhereToLand() {
        let scroll = NSScrollView(frame: content.bounds)
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 3000))
        let cover = NSView(frame: NSRect(x: 100, y: 100, width: 200, height: 100))
        document.addSubview(cover)
        scroll.documentView = document
        content.addSubview(scroll)
        let gallery = DetailImageGallery()
        gallery.coverView = cover
        scroll.contentView.scroll(to: .zero)
        XCTAssertNotNil(gallery.frameInWindow(of: .cover))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1500))
        XCTAssertNil(gallery.frameInWindow(of: .cover))
    }

    /// 左边正文、右边封面；封面的缩略图比原图小
    private func detail() async throws -> (DetailImageGallery, MarkdownPage) {
        let page = MarkdownPage(body)
        page.webView.frame = NSRect(x: 0, y: 0, width: 600, height: 700)
        content.addSubview(page.webView)
        let cover = NSView(frame: NSRect(x: 700, y: 500, width: 200, height: 100))
        content.addSubview(cover)
        let gallery = DetailImageGallery()
        gallery.body = page.coordinator
        gallery.coverView = cover
        try gallery.registerCover(
            url: XCTUnwrap(URL(string: "https://img.invalid/cover.png")),
            thumbnail: NSImage(size: CGSize(width: 400, height: 200))
        )
        await page.waitForImages(2)
        return (gallery, page)
    }
}
