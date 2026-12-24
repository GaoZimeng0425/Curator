@testable import Curator
import XCTest

/// 看大图的几何与翻页列表（纯函数）
final class ImageViewerGeometryTests: XCTestCase {
    private let viewport = CGSize(width: 1000, height: 800)
    private var wide: ImageStage {
        ImageStage(image: CGSize(width: 2000, height: 1000), viewport: viewport)
    }

    private var tall: ImageStage {
        ImageStage(image: CGSize(width: 500, height: 1000), viewport: viewport)
    }

    // MARK: 适合窗口与双击

    func testFitShowsWholeImageCentered() {
        XCTAssertEqual(wide.frame(for: .fit), CGRect(x: 0, y: 150, width: 1000, height: 500))
        XCTAssertEqual(tall.frame(for: .fit), CGRect(x: 300, y: 0, width: 400, height: 800))
    }

    func testFillScaleCoversWindowAndIsAtLeastTwice() {
        XCTAssertEqual(tall.fillScale, 2.5, "竖图放大到铺满窗口宽")
        XCTAssertEqual(wide.fillScale, 2, "铺满只要 1.6 倍时取 2 倍")
    }

    func testVeryLongImageStillFillsTheWindow() {
        let strip = ImageStage(image: CGSize(width: 100, height: 4000), viewport: viewport)
        let filled = strip.zoom(.fit, to: strip.fillScale, around: CGPoint(x: 500, y: 400))
        XCTAssertEqual(strip.frame(for: filled).width, 1000, accuracy: 0.001, "长截图双击铺满窗口宽，不被倍数上限卡住")
    }

    // MARK: 缩放

    func testZoomKeepsThePointUnderThePointer() {
        let zoomed = wide.zoom(.fit, to: 4, around: CGPoint(x: 250, y: 400))
        let frame = wide.frame(for: zoomed)
        XCTAssertEqual(frame.size, CGSize(width: 4000, height: 2000))
        XCTAssertEqual((250 - frame.minX) / frame.width, 0.25, accuracy: 0.0001, "指针底下原来是图的四分之一处，放大后还是")
    }

    func testZoomStaysBetweenFitAndSixTimes() {
        let center = CGPoint(x: 500, y: 400)
        XCTAssertEqual(wide.zoom(.fit, to: 40, around: center).scale, 6)
        let zoomed = wide.zoom(.fit, to: 3, around: CGPoint(x: 0, y: 0))
        XCTAssertEqual(wide.zoom(zoomed, to: 0.4, around: center), .fit, "捏到底回到适合窗口，位置也归中")
    }

    // MARK: 平移

    func testPanStopsAtTheImageEdges() {
        let zoomed = ImageZoom(scale: 2, offset: .zero)
        let frame = wide.frame(for: wide.pan(zoomed, by: CGSize(width: 9999, height: -9999)))
        XCTAssertEqual(frame.minX, 0, "拖到头，图的左缘贴着窗口左缘")
        XCTAssertEqual(frame.maxY, 800, "图的下缘贴着窗口下缘")
    }

    func testPanDoesNotMoveTheAxisThatFits() {
        // 1.2 倍时高 600，仍比窗口矮：竖直方向居中不动
        let panned = wide.pan(ImageZoom(scale: 1.2, offset: .zero), by: CGSize(width: 30, height: 80))
        XCTAssertEqual(panned.offset, CGSize(width: 30, height: 0))
    }

    func testWindowCoordinatesFlipToTopLeft() {
        XCTAssertEqual(
            ImageStage.viewportFrame(
                fromWindow: CGRect(x: 10, y: 20, width: 30, height: 40),
                viewport: CGSize(width: 100, height: 200)
            ),
            CGRect(x: 10, y: 140, width: 30, height: 40)
        )
    }

    // MARK: 双指横扫

    func testOneSwipeTurnsAtMostOnePage() {
        var swipe = PageSwipe()
        XCTAssertEqual(swipe.move(by: CGSize(width: -30, height: 0)), 0)
        XCTAssertEqual(swipe.move(by: CGSize(width: -40, height: 0)), 1, "往左扫过 60 点 = 下一张")
        XCTAssertEqual(swipe.move(by: CGSize(width: -400, height: 0)), 0, "同一次手势（含惯性）不连翻")

        var back = PageSwipe()
        XCTAssertEqual(back.move(by: CGSize(width: 90, height: 5)), -1)

        var vertical = PageSwipe()
        XCTAssertEqual(vertical.move(by: CGSize(width: 70, height: 200)), 0, "竖着滚不翻页")
    }
}

final class ImageGalleryTests: XCTestCase {
    private func image(_ address: String, _ place: ViewerImage.Place) throws -> ViewerImage {
        try ViewerImage(url: XCTUnwrap(URL(string: address)), place: place, displaySize: CGSize(width: 200, height: 100))
    }

    func testCoverComesFirstAndItsDuplicateInBodyIsDropped() throws {
        let cover = try image("https://a.example/cover.png", .cover)
        let body = try [
            image("https://a.example/1.png", .body(0)),
            image("https://A.example/cover.png#top", .body(2)),
            image("https://a.example/2.png", .body(3)),
            image("https://a.example/1.png", .body(4)),
        ]
        let gallery = ImageGallery.images(cover: cover, body: body)
        XCTAssertEqual(gallery.map(\.place), [.cover, .body(0), .body(3), .body(4)])
        XCTAssertEqual(ImageGallery.index(of: body[2], in: gallery), 2, "点哪张先显示哪张")
        XCTAssertEqual(ImageGallery.index(of: body[1], in: gallery), 0, "和封面同一地址的那张，点了显示封面")
        XCTAssertEqual(ImageGallery.images(cover: nil, body: body).count, 4, "没有封面时正文图全都算")
    }

    func testCaptionPrefersMeaningfulAltThenHeading() throws {
        let url = try XCTUnwrap(URL(string: "https://a.example/docs/packet-list.png"))
        func caption(_ alt: String, _ heading: String = "抓包列表") -> String? {
            ImageGallery.caption(alt: alt, heading: heading, url: url)
        }
        XCTAssertEqual(caption("  按应用\n分组  "), "按应用 分组")
        XCTAssertEqual(caption(""), "抓包列表")
        XCTAssertEqual(caption("Screenshot 2026-12-01.PNG"), "抓包列表", "只是文件名")
        XCTAssertEqual(caption("packet-list"), "抓包列表", "去了扩展名还是文件名")
        XCTAssertEqual(caption("image"), "抓包列表", "编辑器自动填的占位词")
        XCTAssertNil(caption("", " "), "都没有就不出")
    }
}
