import AppKit
@testable import Curator
import WebKit
import XCTest

/// 看大图测试共用的桩：图由它给，不联网
@MainActor
final class StubLoader: OriginalImageLoading {
    static let originalSize = CGSize(width: 2000, height: 1000)

    private(set) var requests: [URL] = []
    private var failures: Int

    init(failures: Int) {
        self.failures = failures
    }

    func image(at url: URL) async throws -> NSImage {
        requests.append(url)
        if failures > 0 {
            failures -= 1
            throw URLError(.notConnectedToInternet)
        }
        return NSImage(size: Self.originalSize)
    }
}

@MainActor
final class StubHome: ImageViewerHome {
    var frames: [ViewerImage.Place: CGRect] = [:]
    private(set) var isRestored = false

    func frameInWindow(of place: ViewerImage.Place) -> CGRect? {
        frames[place]
    }

    func thumbnail(of _: ViewerImage.Place) async -> NSImage? {
        nil
    }

    func viewerDidShow(_: ViewerImage.Place?) {
        isRestored = false
    }

    func viewerDidClose() {
        isRestored = true
    }

    func remeasure() {}
}

/// 一页渲染好的正文
@MainActor
final class MarkdownPage {
    let coordinator = MarkdownWebCoordinator()
    let webView: MarkdownBodyWebView
    private(set) var clicks: [(clicked: ViewerImage, all: [ViewerImage])] = []
    private(set) var openedLinks: [URL?] = []

    init(_ markdown: String, source: String? = nil, pool: MarkdownWebViewPool = MarkdownWebViewPool()) {
        webView = pool.dequeue(coordinator: coordinator)
        webView.frame = NSRect(x: 0, y: 0, width: 600, height: 800)
        coordinator.onOpenImage = { [weak self] clicked, all in
            self?.clicks.append((clicked.image, all.map(\.image)))
        }
        coordinator.onOpenLink = { [weak self] in self?.openedLinks.append($0) }
        coordinator.load(markdown: markdown, baseURL: MarkdownHTML.baseURL(for: source), into: webView)
    }

    @discardableResult
    func run(_ script: String) async -> Any? {
        await withCheckedContinuation { continuation in
            webView.evaluateJavaScript("(() => { const value = \(script); return value ?? null; })()", in: nil, in: .defaultClient) { result in
                nonisolated(unsafe) let value = try? result.get()
                continuation.resume(returning: value)
            }
        }
    }

    func click(image index: Int) async {
        let before = clicks.count + openedLinks.count
        await run("document.images[\(index)].click()")
        await wait { self.clicks.count + self.openedLinks.count > before }
    }

    /// 等到正文提交完、能放大的图正好这么多
    func waitForImages(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 400 {
            let ready = await run("document.getElementById('curator-body') !== null") as? Bool ?? false
            if ready, await coordinator.images().count == count {
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("等了 20 秒，正文里的图还不是 \(count) 张", file: file, line: line)
    }

    func wait(until condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 500 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), "等了 5 秒没有动静", file: file, line: line)
    }
}
