import AppKit
import SwiftUI

// MARK: - 看大图：每个主窗口一个入口（三种详情都走它）

//
// 大图层直接加在窗口的框架视图上、压在标题栏上面：详情栏、网格浮层、来源目录浮层都是窗口内容里的一块，
// 从 SwiftUI 里叠一层会被它们裁掉，也盖不住工具栏。随窗口缩放、圆角跟窗口走。

@Observable
final class ImageViewerCenter {
    private(set) var model: ImageViewerModel?
    @ObservationIgnored private var overlay: ImageViewerOverlay?
    private let loader: any OriginalImageLoading

    init(loader: any OriginalImageLoading = OriginalImageLoader()) {
        self.loader = loader
    }

    /// 从打开到完全收回都算
    var isPresented: Bool {
        model != nil
    }

    func present(
        _ images: [ViewerImage],
        opening clicked: ViewerImage,
        thumbnail: NSImage?,
        from home: any ImageViewerHome,
        in window: NSWindow,
        reducesMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
        openLink: @escaping (URL) -> Void
    ) {
        // 双击正文图会来两次点击，已经开着就不再开
        guard model == nil, !images.isEmpty, let canvas = ImageViewerOverlay.canvas(of: window) else { return }
        let model = ImageViewerModel(
            images: images,
            opening: clicked,
            thumbnail: thumbnail,
            viewport: canvas.bounds.size,
            home: home,
            loader: loader,
            reducesMotion: reducesMotion,
            openLink: openLink,
            onClosed: { [weak self] in self?.dismiss() }
        )
        self.model = model
        overlay = ImageViewerOverlay(model: model, on: canvas, in: window)
    }

    private func dismiss() {
        overlay?.remove()
        overlay = nil
        model = nil
    }

    /// 大图开着时键盘归它：左右翻页、Esc 关掉，别的单键一律吃掉（不漏给底下的列表、搜索框和详情浮层）。
    /// 带 ⌘ / ⌃ / ⌥ 的照常走菜单。返回 true = 已处理，别再往下传
    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard
            let model, let overlay, event.window === overlay.window,
            event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        else { return false }
        switch event.charactersIgnoringModifiers {
        case "\u{1B}": model.close()
        case "\u{F702}": model.step(by: -1)
        case "\u{F703}": model.step(by: 1)
        default: break
        }
        return true
    }
}

/// 盖在窗口最上面的那一层
final class ImageViewerOverlay {
    private(set) weak var window: NSWindow?
    private let view: NSView
    private let wasMovable: Bool
    /// 全屏时系统把标题栏挪进另一个窗口、浮在主窗口上面：大图开着时让它透明
    private weak var detachedTitlebar: NSWindow?

    /// 窗口的框架视图：标题栏和内容都在它里面
    static func canvas(of window: NSWindow) -> NSView? {
        window.contentView?.superview
    }

    init(model: ImageViewerModel, on canvas: NSView, in window: NSWindow) {
        // 图底的纸色跟详情栏此刻的外观走；大图层自己固定深色，玻璃按钮的墨字才读得清
        var paper = NSColor.clear
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            paper = NSColor(Design.Palette.surfaceDetail).usingColorSpace(.sRGB) ?? .clear
        }
        let host = NSHostingView(rootView: ImageViewerView(model: model, paper: Color(nsColor: paper)))
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = canvas.bounds
        host.autoresizingMask = [.width, .height]
        canvas.addSubview(host, positioned: .above, relativeTo: nil)
        view = host
        self.window = window
        // 顶上那一条原本拖着能移动窗口：大图开着时拖动是平移图
        wasMovable = window.isMovable
        window.isMovable = false
        if let titlebar = window.standardWindowButton(.closeButton)?.window, titlebar !== window {
            titlebar.alphaValue = 0
            detachedTitlebar = titlebar
        }
    }

    func remove() {
        view.removeFromSuperview()
        window?.isMovable = wasMovable
        detachedTitlebar?.alphaValue = 1
    }
}
