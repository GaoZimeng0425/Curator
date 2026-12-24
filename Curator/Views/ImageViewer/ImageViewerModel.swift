import AppKit
import SwiftUI

// MARK: - 看大图：一次打开从头到尾的状态

/// 详情那一侧：大图从哪儿来、收回到哪儿去
protocol ImageViewerHome: AnyObject {
    /// 原图此刻在窗口里的方框（窗口坐标，左下角原点）；滚出屏幕或已经不在了 = nil
    func frameInWindow(of place: ViewerImage.Place) -> CGRect?
    /// 详情里已经显示着的那张，原图取到之前先顶着
    func thumbnail(of place: ViewerImage.Place) async -> NSImage?
    /// 大图开着、正停在这一张：原位那张先藏起来；nil = 都不藏
    func viewerDidShow(_ place: ViewerImage.Place?)
    func viewerDidClose()
    /// 窗口尺寸变了，重新量一遍位置
    func remeasure()
}

@Observable
final class ImageViewerModel {
    enum Phase {
        /// 还停在原位，等第一帧
        case arriving
        case open
        case closing
    }

    enum Load {
        case loading
        case loaded(NSImage)
        case failed
    }

    private(set) var images: [ViewerImage]
    private(set) var index: Int
    private(set) var zoom = ImageZoom.fit
    private(set) var phase = Phase.arriving
    private(set) var viewport: CGSize
    private(set) var loads: [Int: Load] = [:]
    private(set) var thumbnails: [Int: NSImage]
    /// 起飞 / 降落的方框；nil = 不做位移，只淡入淡出
    private var landing: CGRect?

    /// 系统开了「减弱动态效果」：不做位移，只淡入淡出
    let reducesMotion: Bool

    /// 从哪儿点开的：没翻过页就收回到那儿（和封面同一地址的正文图，点它开的就回它那儿）
    private let origin: (index: Int, place: ViewerImage.Place)
    private weak var home: (any ImageViewerHome)?
    private let loader: any OriginalImageLoading
    private let openLink: (URL) -> Void
    private let onClosed: () -> Void
    private var tasks: [Int: Task<Void, Never>] = [:]

    init(
        images: [ViewerImage],
        opening clicked: ViewerImage,
        thumbnail: NSImage?,
        viewport: CGSize,
        home: any ImageViewerHome,
        loader: any OriginalImageLoading,
        reducesMotion: Bool,
        openLink: @escaping (URL) -> Void,
        onClosed: @escaping () -> Void
    ) {
        let start = ImageGallery.index(of: clicked, in: images) ?? 0
        self.images = images
        index = start
        origin = (start, clicked.place)
        thumbnails = thumbnail.map { [start: $0] } ?? [:]
        self.viewport = viewport
        self.home = home
        self.loader = loader
        self.reducesMotion = reducesMotion
        self.openLink = openLink
        self.onClosed = onClosed
        landing = landingFrame()
    }

    // MARK: 显示

    var current: ViewerImage {
        images[index]
    }

    var isOpen: Bool {
        phase == .open
    }

    /// 「3 / 11」；只有一张不出
    var counter: String? {
        images.count > 1 ? "\(index + 1) / \(images.count)" : nil
    }

    /// 要画的几张：当前这张，开着时连同左右两张（翻页时一起滑）
    var pages: [Int] {
        guard isOpen else { return [index] }
        return (index - 1 ... index + 1).filter(images.indices.contains)
    }

    func picture(_ page: Int) -> NSImage? {
        if case let .loaded(image) = loads[page] {
            return image
        }
        return thumbnails[page]
    }

    func frame(ofPage page: Int) -> CGRect {
        let stage = stage(page)
        guard page == index else {
            let slide = CGFloat(page - index) * (viewport.width + Design.Metrics.imageViewerPageGap)
            return stage.frame(for: .fit).offsetBy(dx: slide, dy: 0)
        }
        let resting = stage.frame(for: zoom)
        return isOpen ? resting : landing ?? resting
    }

    var imageOpacity: Double {
        isOpen || landing != nil ? 1 : 0
    }

    /// 封面在详情里是圆角的，起飞和降落时跟它一致
    func cornerRadius(ofPage page: Int) -> CGFloat {
        !isOpen && images[page].place == .cover ? Design.Radius.lg : 0
    }

    private func stage(_ page: Int) -> ImageStage {
        ImageStage(image: picture(page)?.size ?? images[page].displaySize, viewport: viewport)
    }

    // MARK: 开

    /// 第一帧（图还在原位）画出来之后调
    func arrive() {
        guard phase == .arriving else { return }
        withAnimation(landing == nil ? fade : Design.Motion.imageViewer(Design.Motion.imageViewerOpenSeconds)) {
            phase = .open
        }
        settle()
    }

    /// 封面先开、正文图随后才问到：接在后面，不动当前这张
    func append(_ more: [ViewerImage]) {
        guard phase != .closing, !more.isEmpty else { return }
        images += more
        if isOpen {
            loadNearby()
        }
    }

    // MARK: 翻页

    func step(by delta: Int) {
        let target = min(max(index + delta, 0), images.count - 1)
        guard isOpen, target != index else { return }
        withAnimation(move) {
            index = target
            zoom = .fit
        }
        settle()
    }

    /// 停在当前这张：原位藏起来，取它和左右两张的原图，更远的放掉（一条里几十张大图全留着太占内存）
    private func settle() {
        home?.viewerDidShow(reducesMotion ? nil : homePlace)
        for page in tasks.keys where abs(page - index) > 1 {
            tasks.removeValue(forKey: page)?.cancel()
        }
        loads = loads.filter { abs($0.key - index) <= 1 }
        thumbnails = thumbnails.filter { abs($0.key - index) <= 1 }
        loadNearby()
    }

    private func loadNearby() {
        for page in [index, index + 1, index - 1] where images.indices.contains(page) {
            if picture(page) == nil {
                loadThumbnail(page)
            }
            if loads[page] == nil {
                load(page)
            }
        }
    }

    // MARK: 取图

    /// 当前这张没取到，点一下重试
    func retry() {
        guard case .failed = loads[index] else { return }
        load(index)
    }

    private func load(_ page: Int) {
        loads[page] = .loading
        let url = images[page].url
        tasks[page] = Task { [weak self, loader] in
            let image = try? await loader.image(at: url)
            guard !Task.isCancelled else { return }
            self?.loads[page] = image.map(Load.loaded) ?? .failed
        }
    }

    private func loadThumbnail(_ page: Int) {
        guard let home else { return }
        let place = images[page].place
        Task { [weak self] in
            guard let image = await home.thumbnail(of: place), let self, abs(page - index) <= 1 else { return }
            thumbnails[page] = image
        }
    }

    // MARK: 缩放与平移

    /// 双击：在「适合窗口」和「放大」之间切换
    func toggleZoom(at point: CGPoint) {
        guard isOpen else { return }
        let stage = stage(index)
        withAnimation(move) {
            zoom = zoom.isZoomed ? .fit : stage.zoom(zoom, to: stage.fillScale, around: point)
        }
    }

    /// 触控板捏合：magnification 是这一下比上一下多放大几成
    func magnify(by magnification: CGFloat, at point: CGPoint) {
        guard isOpen else { return }
        zoom = stage(index).zoom(zoom, to: zoom.scale * (1 + magnification), around: point)
    }

    func pan(by delta: CGSize) {
        guard isOpen, zoom.isZoomed else { return }
        zoom = stage(index).pan(zoom, by: delta)
    }

    func resize(to size: CGSize) {
        guard size != viewport, size.width > 0, size.height > 0 else { return }
        viewport = size
        zoom = stage(index).clamped(zoom)
        home?.remeasure()
    }

    // MARK: 点按与收回

    /// 点图以外的黑底 = 关掉；点在图上不动
    func click(at point: CGPoint) {
        guard isOpen, !frame(ofPage: index).contains(point) else { return }
        close()
    }

    func followLink() {
        if let link = current.link {
            openLink(link)
        }
    }

    func close() {
        guard phase != .closing else { return }
        landing = landingFrame()
        let lands = landing != nil
        let seconds = lands ? Design.Motion.imageViewerCloseSeconds : Design.Motion.imageViewerFadeSeconds
        withAnimation(lands ? Design.Motion.imageViewer(seconds) : fade) {
            phase = .closing
        }
        if !lands {
            home?.viewerDidClose()
        }
        tasks.values.forEach { $0.cancel() }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if lands {
                // 先让原位那张露出来，再撤掉盖在它上面的这张：正文在另一个进程里画，隔一两帧才到，不留空当
                home?.viewerDidClose()
                try? await Task.sleep(for: .milliseconds(50))
            }
            onClosed()
        }
    }

    private var homePlace: ViewerImage.Place {
        index == origin.index ? origin.place : current.place
    }

    /// 原位在大图坐标里的方框；减弱动态效果、原位滚出屏幕时没有
    private func landingFrame() -> CGRect? {
        guard !reducesMotion, let frame = home?.frameInWindow(of: homePlace) else { return nil }
        let landing = ImageStage.viewportFrame(fromWindow: frame, viewport: viewport)
        return landing.intersects(CGRect(origin: .zero, size: viewport)) ? landing : nil
    }

    // MARK: 动效

    private var fade: Animation {
        .easeOut(duration: Design.Motion.imageViewerFadeSeconds)
    }

    private var move: Animation? {
        reducesMotion ? nil : Design.Motion.imageViewer(Design.Motion.imageViewerMoveSeconds)
    }
}
