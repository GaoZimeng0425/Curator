import AppKit
import SwiftUI

// MARK: - 一条详情里的图：封面和正文各自登记，点哪张都凑成同一个翻页列表

//
// 跟着详情视图走（DetailImageScope），换一条就是新的一个；正文图每次现问 WebView，不留底——
// WebView 是复用的，留底就可能把上一条的图带进来。

@Observable
final class DetailImageGallery: ImageViewerHome {
    private struct Cover {
        let image: ViewerImage
        let thumbnail: NSImage
    }

    /// 大图正停在封面上：原位先藏起来
    private(set) var concealsCover = false

    @ObservationIgnored private var cover: Cover?
    @ObservationIgnored weak var coverView: NSView?
    @ObservationIgnored weak var body: MarkdownWebCoordinator?
    @ObservationIgnored private var bodyFrames: [Int: CGRect] = [:]
    @ObservationIgnored private var isShowing = false

    // MARK: 登记

    /// 封面显示出来之后登记（没显示出来的封面不算一张）
    func registerCover(url: URL, thumbnail: NSImage) {
        cover = Cover(
            image: ViewerImage(url: url, place: .cover, displaySize: thumbnail.size),
            thumbnail: thumbnail
        )
    }

    private var visibleCover: Cover? {
        coverView?.window == nil ? nil : cover
    }

    // MARK: 点开

    /// 点封面：先开封面，正文图问到了再接在后面
    func openCover(in viewer: ImageViewerCenter, openLink: @escaping (URL) -> Void) {
        guard let cover = visibleCover, let window = coverView?.window else { return }
        viewer.present(
            [cover.image],
            opening: cover.image,
            thumbnail: cover.thumbnail,
            from: self,
            in: window,
            openLink: openLink
        )
        let model = viewer.model
        Task {
            let images = await measureBody()
            model?.append(Array(ImageGallery.images(cover: cover.image, body: images).dropFirst()))
        }
    }

    /// 点正文图：先拿到它此刻的样子再开，放大的第一帧就有图
    func openBody(
        _ clicked: BodyImage,
        among all: [BodyImage],
        in viewer: ImageViewerCenter,
        openLink: @escaping (URL) -> Void
    ) {
        remember(all)
        Task {
            let thumbnail = await body?.snapshot(of: clicked.frame)
            guard let window = body?.webView?.window else { return }
            viewer.present(
                ImageGallery.images(cover: visibleCover?.image, body: all.map(\.image)),
                opening: clicked.image,
                thumbnail: thumbnail,
                from: self,
                in: window,
                openLink: openLink
            )
        }
    }

    // MARK: 量位置

    private func remember(_ images: [BodyImage]) {
        bodyFrames = images.reduce(into: [:]) { frames, entry in
            if case let .body(number) = entry.image.place {
                frames[number] = entry.frame
            }
        }
    }

    private func measureBody() async -> [ViewerImage] {
        let images = await body?.images() ?? []
        remember(images)
        return images.map(\.image)
    }

    /// 窗口尺寸或正文高度变了：大图开着才需要重量
    func remeasure() {
        guard isShowing else { return }
        Task { _ = await measureBody() }
    }

    // MARK: ImageViewerHome

    func frameInWindow(of place: ViewerImage.Place) -> CGRect? {
        switch place {
        case .cover:
            guard let coverView else { return nil }
            return Self.visibleFrame(coverView.bounds, in: coverView)
        case let .body(number):
            guard let webView = body?.webView, let frame = bodyFrames[number] else { return nil }
            return Self.visibleFrame(frame, in: webView)
        }
    }

    /// 在视图里的方框 → 窗口坐标；整个滚出可见范围 = nil
    private static func visibleFrame(_ frame: CGRect, in view: NSView) -> CGRect? {
        guard view.window != nil, view.visibleRect.intersects(frame) else { return nil }
        return view.convert(frame, to: nil)
    }

    func thumbnail(of place: ViewerImage.Place) async -> NSImage? {
        switch place {
        case .cover:
            return cover?.thumbnail
        case let .body(number):
            guard let frame = bodyFrames[number] else { return nil }
            return await body?.snapshot(of: frame)
        }
    }

    func viewerDidShow(_ place: ViewerImage.Place?) {
        isShowing = true
        concealsCover = place == .cover
        if case let .body(number) = place {
            body?.presentViewer(hiding: number)
        } else {
            body?.presentViewer(hiding: nil)
        }
    }

    func viewerDidClose() {
        isShowing = false
        concealsCover = false
        body?.dismissViewer()
    }
}

extension EnvironmentValues {
    @Entry var detailImages: DetailImageGallery?
}

/// 包住一条详情的内容：里面的封面和正文图算同一组
struct DetailImageScope<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var gallery = DetailImageGallery()

    var body: some View {
        content().environment(\.detailImages, gallery)
    }
}

/// 拿到 SwiftUI 视图背后的 NSView：要它此刻在窗口里的位置时现问
struct ViewAnchor: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context _: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ view: NSView, context _: Context) {
        onResolve(view)
    }
}
