import AppKit
@testable import Curator
import Kingfisher
import SwiftUI
import XCTest

/// 图片组件与封面：真视图放进不上屏的窗口，图从回环小服务器取，缓存写临时目录
@MainActor
final class LoadingImageTests: XCTestCase {
    private var cacheRoot: URL!
    private var appCache: ImageCache!
    private var window: NSWindow!
    private var server: ImageStubServer!

    override func setUp() async throws {
        cacheRoot = FileManager.default.temporaryDirectory.appending(path: "curator-images-\(UUID().uuidString)")
        appCache = KingfisherManager.shared.cache
        KingfisherManager.shared.cache = try ImageCache(name: "test", cacheDirectoryURL: cacheRoot)
        window = NSWindow(
            contentRect: NSRect(x: -9000, y: -9000, width: 1000, height: 700),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
    }

    override func tearDown() async throws {
        window.close()
        server?.stop()
        KingfisherManager.shared.cache = appCache
        try? FileManager.default.removeItem(at: cacheRoot)
    }

    // MARK: 组件

    func testPictureArrivesAfterLoading() async throws {
        server = try ImageStubServer(["/a.png": [.held(width: 40, height: 20)]])
        let probe = show(.image(server.url("/a.png")))
        await wait { self.server.requestCount("/a.png") == 1 }
        XCTAssertEqual(probe.phases, [.loading])
        server.release()
        await wait { probe.phases.count == 2 }
        XCTAssertEqual(probe.phases, [.loading, .loaded(aspect: 2)])
        XCTAssertEqual(probe.pictures, [server.url("/a.png")])
        XCTAssertNil(probe.retry, "出图了不画失败的样子")
    }

    func testRetryAsksTheServerAgain() async throws {
        server = try ImageStubServer(["/a.png": [.status(503), .picture(width: 40, height: 20)]])
        let probe = show(.image(server.url("/a.png")))
        await wait { probe.retry != nil }
        XCTAssertEqual(probe.phases, [.loading, .failed])
        probe.retry?()
        await wait { probe.phases.count == 4 }
        XCTAssertEqual(probe.phases, [.loading, .failed, .loading, .loaded(aspect: 2)])
        XCTAssertEqual(server.requestCount("/a.png"), 2)
    }

    func testBrokenAddressAndNonPictureShowTheFallbackForGood() async throws {
        server = try ImageStubServer(["/404.png": [.status(404)], "/page.png": [.text("<html>登录</html>")]])
        for path in ["/404.png", "/page.png"] {
            let probe = show(.image(server.url(path)))
            await wait { probe.retry != nil }
            probe.retry?()
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(probe.phases, [.loading, .unavailable], path)
            XCTAssertEqual(server.requestCount(path), 1, "再取也一样，不重新请求")
        }
    }

    func testNoSourceGoesStraightToTheFallback() async {
        let probe = show(nil)
        await wait { probe.retry != nil }
        XCTAssertEqual(probe.phases, [.unavailable])
    }

    func testLookingForThePageImageCountsAsLoading() async throws {
        server = try ImageStubServer(["/og.png": [.picture(width: 40, height: 20)]])
        let page = server.url("/page-\(UUID().uuidString)")
        let fetcher = SlowPageFetcher(image: server.url("/og.png"))
        let resolver = PreviewImageResolver(root: cacheRoot.appending(path: "pages"), fetcher: fetcher)
        let probe = show(.page(page), resolver: resolver)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(probe.phases, [.loading], "地址还没找到，不能画成没有图")
        XCTAssertNil(probe.retry)
        await fetcher.finish()
        await wait { probe.phases.count == 2 }
        XCTAssertEqual(probe.phases, [.loading, .loaded(aspect: 2)])
    }

    // MARK: 封面

    func testCoverHoldsItsPlaceThenTakesThePictureShape() async throws {
        server = try ImageStubServer(["/square.png": [.held(width: 500, height: 500)]])
        let source = PreviewSource.image(server.url("/square.png"))
        let gallery = openDetail(cover: source)
        await wait { self.server.requestCount("/square.png") == 1 }
        XCTAssertEqual(coverFrame(gallery), CGRect(x: 213.5, y: 0, width: 573, height: 300), "默认比例、封顶高度、水平居中")
        server.release()
        await wait { self.coverFrame(gallery)?.width == 300 }
        XCTAssertEqual(coverFrame(gallery), CGRect(x: 350, y: 0, width: 300, height: 300), "出图后是图自己的比例")

        KingfisherManager.shared.cache.clearMemoryCache()
        let again = openDetail(cover: source)
        XCTAssertEqual(coverFrame(again), CGRect(x: 350, y: 0, width: 300, height: 300), "第二次打开一上来就是真实比例")
    }

    func testCoverPlaceholderFitsANarrowColumn() async throws {
        server = try ImageStubServer(["/a.png": [.held(width: 40, height: 20)]])
        window.setContentSize(NSSize(width: 382, height: 700))
        let gallery = openDetail(cover: .image(server.url("/a.png")))
        await wait { self.server.requestCount("/a.png") == 1 }
        XCTAssertEqual(coverFrame(gallery), CGRect(x: 0, y: 0, width: 382, height: 200))
    }

    func testCoverKeepsItsPlaceWhenRetryMayHelpAndLeavesNoGapWhenItCannot() async throws {
        server = try ImageStubServer(["/busy.png": [.status(503)], "/gone.png": [.status(404)]])
        let busy = openDetail(cover: .image(server.url("/busy.png")))
        await wait { self.server.requestCount("/busy.png") == 1 }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(coverFrame(busy)?.size, CGSize(width: 573, height: 300), "重试的字写在原来的占位上")

        let gone = openDetail(cover: .image(server.url("/gone.png")))
        XCTAssertNotNil(coverFrame(gone), "取回来之前先占位")
        await wait { self.coverFrame(gone) == nil }
        XCTAssertEqual(window.contentView?.fittingSize.height, 10, "只剩后面那一块：没有空框，也没多出间距")
    }

    // MARK: 摆放

    private final class Probe {
        var phases: [ImagePhase] = []
        var pictures: [URL?] = []
        var retry: (() -> Void)?
    }

    private func show(_ source: PreviewSource?, resolver: PreviewImageResolver? = nil) -> Probe {
        let probe = Probe()
        let image = LoadingImage(
            source: source,
            fitting: CGSize(width: 100, height: 100),
            onPicture: { probe.pictures.append($0.url) },
            onPhase: { probe.phases.append($0) },
            fallback: { retry in Color.clear.onAppear { probe.retry = retry } }
        )
        if let resolver {
            present(image.environment(\.previewImageResolver, resolver))
        } else {
            present(image)
        }
        return probe
    }

    /// 封面贴着顶，下面隔 24 有一块 10 高的内容
    private func openDetail(cover: PreviewSource) -> DetailImageGallery {
        let gallery = DetailImageGallery()
        present(
            VStack(spacing: 24) {
                DetailCover(source: cover)
                Color.clear.frame(height: 10)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .environment(\.detailImages, gallery)
        )
        return gallery
    }

    private func present(_ view: some View) {
        window.contentView = NSHostingView(rootView: view)
        window.orderBack(nil)
        window.contentView?.layoutSubtreeIfNeeded()
    }

    /// 封面在窗口里的方框（左上角原点）；不在屏上 = nil
    private func coverFrame(_ gallery: DetailImageGallery) -> CGRect? {
        window.contentView?.layoutSubtreeIfNeeded()
        guard let view = gallery.coverView, let height = view.window?.contentView?.bounds.height else { return nil }
        let frame = view.convert(view.bounds, to: nil)
        return CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
    }

    private func wait(until condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 500 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), "等了 5 秒没有动静", file: file, line: line)
    }
}

/// 读页面读到一半停住，finish() 之后才给出图片地址
private actor SlowPageFetcher: PreviewPageFetching {
    private let image: URL
    private var isFinished = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(image: URL) {
        self.image = image
    }

    func previewImageURL(for _: URL) async throws -> URL? {
        if !isFinished {
            await withCheckedContinuation { waiters.append($0) }
        }
        return image
    }

    func finish() {
        isFinished = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}
