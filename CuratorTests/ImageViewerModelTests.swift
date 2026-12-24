import AppKit
@testable import Curator
import SwiftUI
import XCTest

/// 看大图的行为：翻页、取图与重试、点按、收回、键盘。图由桩给，不联网
@MainActor
final class ImageViewerModelTests: XCTestCase {
    // MARK: 翻页

    func testArrowKeysTurnPagesAndStopAtBothEnds() throws {
        let stage = try Stage(count: 3)
        XCTAssertEqual(stage.model.counter, "1 / 3")
        XCTAssertTrue(stage.press(.left))
        XCTAssertEqual(stage.model.index, 0, "第一张再往左不动")
        for _ in 0 ..< 5 {
            XCTAssertTrue(stage.press(.right))
        }
        XCTAssertEqual(stage.model.index, 2, "最后一张再往右不动")
        XCTAssertEqual(stage.model.counter, "3 / 3")
    }

    func testSingleImageShowsNoCounter() throws {
        XCTAssertNil(try Stage(count: 1).model.counter)
    }

    func testTurningThePageResetsZoom() throws {
        let stage = try Stage(count: 2)
        stage.model.toggleZoom(at: CGPoint(x: 500, y: 350))
        XCTAssertTrue(stage.model.zoom.isZoomed)
        _ = stage.press(.right)
        XCTAssertEqual(stage.model.zoom, .fit)
    }

    func testBodyImagesJoinAfterTheCoverWithoutMovingIt() throws {
        let stage = try Stage(count: 1)
        try stage.model.append([Stage.image(7)])
        XCTAssertEqual(stage.model.counter, "1 / 2")
        _ = stage.press(.right)
        XCTAssertEqual(stage.model.current.place, .body(7))
    }

    // MARK: 缩放

    func testDoubleClickTogglesBetweenFitAndFill() throws {
        let stage = try Stage(count: 1)
        let center = CGPoint(x: 500, y: 350)
        stage.model.toggleZoom(at: center)
        XCTAssertEqual(stage.model.frame(ofPage: 0).size, CGSize(width: 2000, height: 1000), "2:1 的图在 1000×700 里放到 2 倍")
        stage.model.toggleZoom(at: center)
        XCTAssertEqual(stage.model.frame(ofPage: 0), CGRect(x: 0, y: 100, width: 1000, height: 500))
    }

    func testPanOnlyWorksWhenZoomed() throws {
        let stage = try Stage(count: 1)
        stage.model.pan(by: CGSize(width: 50, height: 0))
        XCTAssertEqual(stage.model.zoom, .fit)
        stage.model.magnify(by: 1, at: CGPoint(x: 500, y: 350))
        stage.model.pan(by: CGSize(width: 50, height: 0))
        XCTAssertEqual(stage.model.zoom, ImageZoom(scale: 2, offset: CGSize(width: 50, height: 0)))
    }

    // MARK: 取图

    func testFailedImageAsksAgainOnRetry() async throws {
        let stage = try Stage(count: 1, failures: 1)
        await wait("第一次没取到") { stage.model.isFailed }
        XCTAssertNotNil(stage.model.picture(0), "没取到也还显示着已有的那张")
        stage.model.retry()
        await wait("重试取到了") { stage.model.isLoaded }
        XCTAssertEqual(stage.loader.requests.map(\.lastPathComponent), ["0.png", "0.png"], "重试真的又取了一次")
        XCTAssertEqual(stage.model.picture(0)?.size, StubLoader.originalSize, "换成了原图")
    }

    func testAsksForTheOriginalAddress() async throws {
        let stage = try Stage(count: 1)
        await wait("取到了") { stage.model.isLoaded }
        XCTAssertEqual(stage.loader.requests.map(\.absoluteString), ["https://img.invalid/0.png"])
    }

    // MARK: 点按与链接

    func testClickOutsideTheImageClosesClickInsideDoesNot() throws {
        let stage = try Stage(count: 1)
        stage.model.click(at: CGPoint(x: 500, y: 350))
        XCTAssertTrue(stage.model.isOpen, "点在图上不关")
        stage.model.click(at: CGPoint(x: 500, y: 40))
        XCTAssertFalse(stage.model.isOpen, "点黑底关掉")
    }

    func testLinkButtonOpensTheImageLink() throws {
        let link = try XCTUnwrap(URL(string: "https://github.com/o/r/blob/HEAD/docs/demo.md"))
        let stage = try Stage(images: [Stage.image(0, link: link)])
        stage.model.followLink()
        XCTAssertEqual(stage.opened, [link])
    }

    // MARK: 收回

    func testClosingLandsOnTheOriginalSpot() throws {
        let stage = try Stage(count: 1)
        // 窗口坐标左下角原点 → 大图坐标左上角原点
        stage.home.frames[.body(0)] = CGRect(x: 600, y: 100, width: 200, height: 100)
        _ = stage.press(.escape)
        XCTAssertEqual(stage.model.frame(ofPage: 0), CGRect(x: 600, y: 500, width: 200, height: 100))
        XCTAssertEqual(stage.model.imageOpacity, 1)
    }

    func testClosingFadesWhenTheOriginalScrolledAway() throws {
        let stage = try Stage(count: 1)
        stage.home.frames = [:]
        _ = stage.press(.escape)
        XCTAssertEqual(stage.model.frame(ofPage: 0), CGRect(x: 0, y: 100, width: 1000, height: 500), "留在原地")
        XCTAssertEqual(stage.model.imageOpacity, 0, "直接淡出")
    }

    func testReducedMotionOnlyFades() throws {
        let stage = try Stage(count: 1, reducesMotion: true, arrives: false)
        let centered = CGRect(x: 0, y: 100, width: 1000, height: 500)
        XCTAssertEqual(stage.model.frame(ofPage: 0), centered, "不从原位飞出来")
        XCTAssertEqual(stage.model.imageOpacity, 0)
        stage.model.arrive()
        XCTAssertEqual(stage.model.imageOpacity, 1)
        _ = stage.press(.escape)
        XCTAssertEqual(stage.model.frame(ofPage: 0), centered)
        XCTAssertEqual(stage.model.imageOpacity, 0)
    }

    func testDuplicateOfCoverReturnsToWhereItWasClicked() throws {
        let cover = try Stage.image(0, place: .cover)
        let twin = try Stage.image(0, place: .body(4))
        let stage = try Stage(images: [cover, Stage.image(1)], opening: twin)
        stage.home.frames = [
            .cover: CGRect(x: 0, y: 600, width: 100, height: 50),
            .body(4): CGRect(x: 0, y: 0, width: 100, height: 50),
        ]
        XCTAssertEqual(stage.model.index, 0, "和封面同一地址，显示封面那张")
        _ = stage.press(.escape)
        XCTAssertEqual(stage.model.frame(ofPage: 0).minY, 650, "落回点开它的那个位置")
    }

    // MARK: 鼠标（图是 2:1，在 1000×700 的窗口里上下各留 100 点黑底）

    func testClickingTheBackdropClosesClickingTheImageDoesNot() throws {
        let stage = try Stage(count: 1)
        try stage.window.clickViewer(at: Stage.center)
        XCTAssertTrue(stage.model.isOpen, "点在图上不关")
        XCTAssertEqual(stage.model.zoom, .fit)
        try stage.window.clickViewer(at: Stage.backdrop)
        XCTAssertFalse(stage.model.isOpen, "点黑底关掉")
    }

    func testDoubleClickInTheViewerZoomsInAndOut() throws {
        let stage = try Stage(count: 1)
        try stage.window.clickViewer(at: Stage.center)
        try stage.window.clickViewer(at: Stage.center, count: 2)
        XCTAssertEqual(stage.model.frame(ofPage: 0).size, CGSize(width: 2000, height: 1000))
        try stage.window.clickViewer(at: Stage.center)
        try stage.window.clickViewer(at: Stage.center, count: 2)
        XCTAssertEqual(stage.model.zoom, .fit)
        XCTAssertTrue(stage.model.isOpen)
    }

    /// 双击原图：第一下打开大图，第二下才落到大图上
    func testRestOfTheClicksThatOpenedItAreIgnored() throws {
        let stage = try Stage(count: 1)
        try stage.window.clickViewer(at: Stage.center, count: 2)
        XCTAssertEqual(stage.model.zoom, .fit, "不变成放大")
        try stage.window.clickViewer(at: Stage.backdrop, count: 2)
        XCTAssertTrue(stage.model.isOpen, "落在黑底上也不关")
        try stage.window.clickViewer(at: Stage.backdrop, count: 3)
        XCTAssertTrue(stage.model.isOpen, "三连击同样")
        try stage.window.clickViewer(at: Stage.backdrop)
        XCTAssertFalse(stage.model.isOpen, "之后单独点一下黑底照常关")
    }

    func testDraggingPansAndNeverCloses() throws {
        let stage = try Stage(count: 1)
        try stage.window.clickViewer(at: Stage.backdrop, draggingTo: NSPoint(x: 260, y: 40))
        XCTAssertTrue(stage.model.isOpen, "在黑底上拖一下不算点按")
        try stage.window.clickViewer(at: Stage.center)
        try stage.window.clickViewer(at: Stage.center, count: 2)
        try stage.window.clickViewer(at: Stage.center, draggingTo: NSPoint(x: 560, y: 330))
        XCTAssertEqual(stage.model.zoom.offset, CGSize(width: 60, height: 20), "图跟着手走")
    }

    // MARK: 键盘与窗口

    func testEscapeClosesOnlyTheViewer() async throws {
        let stage = try Stage(count: 1)
        XCTAssertFalse(stage.window.isMovable, "大图开着时在顶上拖动不移动窗口")
        XCTAssertTrue(stage.press(.escape), "这一下 Esc 归大图，不再传给底下的详情浮层")
        XCTAssertTrue(stage.press(.escape), "收回途中再按也不漏下去")
        await wait("收回完了") { !stage.center.isPresented }
        XCTAssertFalse(stage.press(.escape), "大图没了，Esc 才轮到详情浮层")
        XCTAssertNil(stage.overlay, "窗口上那一层撤干净")
        XCTAssertTrue(stage.window.isMovable, "收回后窗口照旧能拖")
        XCTAssertTrue(stage.home.isRestored, "原位那张重新露出来")
    }

    func testOtherKeysDoNotLeakButCommandsDo() throws {
        let stage = try Stage(count: 1)
        XCTAssertTrue(stage.press(.letter), "单键不漏给底下的列表和搜索框")
        XCTAssertFalse(stage.press(.letter, modifiers: .command), "⌘ 组合键照常走菜单")
    }

    func testViewerCoversTheTitlebar() throws {
        let stage = try Stage(count: 1)
        let overlay = try XCTUnwrap(stage.overlay)
        let canvas = try XCTUnwrap(overlay.superview)
        for point in [NSPoint(x: 20, y: 690), NSPoint(x: 980, y: 690), NSPoint(x: 500, y: 300)] {
            let hit = try XCTUnwrap(canvas.hitTest(canvas.convert(point, from: nil)))
            XCTAssertTrue(hit.isDescendant(of: overlay), "\(point) 点到的应是大图，不是标题栏或详情")
        }
    }

    // MARK: 工具

    private func wait(_ what: String, until condition: @MainActor () -> Bool) async {
        for _ in 0 ..< 500 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), "等了 5 秒：\(what)")
    }
}

private extension ImageViewerModel {
    var isFailed: Bool {
        if case .failed = loads[index] { true } else { false }
    }

    var isLoaded: Bool {
        if case .loaded = loads[index] { true } else { false }
    }
}

/// 一个 1000×700 的窗口，里面已经打开了大图（窗口不上屏）
@MainActor
private final class Stage {
    enum Key: String {
        case left = "\u{F702}"
        case right = "\u{F703}"
        case escape = "\u{1B}"
        case letter = "a"
    }

    /// 窗口坐标（左下角原点）：图的正中、图下方的黑底
    static let center = NSPoint(x: 500, y: 350)
    static let backdrop = NSPoint(x: 200, y: 40)

    let window: NSWindow
    let center: ImageViewerCenter
    let model: ImageViewerModel
    let loader: StubLoader
    let home = StubHome()
    private(set) var opened: [URL] = []

    convenience init(count: Int, failures: Int = 0, reducesMotion: Bool = false, arrives: Bool = true) throws {
        try self.init(
            images: (0 ..< count).map { try Self.image($0) },
            failures: failures,
            reducesMotion: reducesMotion,
            arrives: arrives
        )
    }

    init(
        images: [ViewerImage],
        opening clicked: ViewerImage? = nil,
        failures: Int = 0,
        reducesMotion: Bool = false,
        arrives: Bool = true
    ) throws {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        loader = StubLoader(failures: failures)
        center = ImageViewerCenter(loader: loader)
        home.frames = [.body(0): CGRect(x: 100, y: 100, width: 200, height: 100)]
        var follow: (URL) -> Void = { _ in }
        center.present(
            images,
            opening: clicked ?? images[0],
            thumbnail: NSImage(size: CGSize(width: 200, height: 100)),
            from: home,
            in: window,
            reducesMotion: reducesMotion,
            openLink: { follow($0) }
        )
        model = try XCTUnwrap(center.model)
        follow = { [weak self] in self?.opened.append($0) }
        if arrives {
            model.arrive()
        }
    }

    static func image(_ number: Int, place: ViewerImage.Place? = nil, link: URL? = nil) throws -> ViewerImage {
        try ViewerImage(
            url: XCTUnwrap(URL(string: "https://img.invalid/\(number).png")),
            place: place ?? .body(number),
            displaySize: CGSize(width: 200, height: 100),
            link: link
        )
    }

    /// 盖在窗口框架上的那一层；没有大图时为空
    var overlay: NSView? {
        window.contentView?.superview?.subviews.first { $0 is NSHostingView<ImageViewerView> }
    }

    /// 返回大图有没有把这个键收下
    func press(_ key: Key, modifiers: NSEvent.ModifierFlags = []) -> Bool {
        // 真键盘的方向键自带 function / numericPad 标志
        let isArrow = key == .left || key == .right
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: isArrow ? modifiers.union([.function, .numericPad]) : modifiers,
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: key.rawValue,
            charactersIgnoringModifiers: key.rawValue,
            isARepeat: false,
            keyCode: 0
        ) else {
            XCTFail("造不出键盘事件")
            return false
        }
        return center.handleKeyDown(event)
    }
}
