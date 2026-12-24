import AppKit
import SwiftUI

// MARK: - 看大图的界面：黑底、图、页码、图注、关闭（requirements §5.7「看大图」）

struct ImageViewerView: View {
    let model: ImageViewerModel
    /// 透明的图垫一层详情栏的底色：README 里的黑线条图直接放在黑底上就看不见了
    let paper: Color

    var body: some View {
        ZStack {
            Design.Palette.imageViewerBackdrop
                .opacity(model.isOpen ? 1 : 0)
            ForEach(model.pages, id: \.self) { page in
                ImageViewerPage(model: model, page: page, paper: paper)
                    .transition(.identity)
            }
            ImageViewerEventSurface(model: model)
            ImageViewerChrome(model: model)
                .opacity(model.isOpen ? 1 : 0)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.resize(to: $0) }
        .onAppear { model.arrive() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("看大图")
        .accessibilityIdentifier("image-viewer")
    }
}

// MARK: - 一张图

private struct ImageViewerPage: View {
    let model: ImageViewerModel
    let page: Int
    let paper: Color

    var body: some View {
        let frame = model.frame(ofPage: page)
        Group {
            if let image = model.picture(page) {
                PlayableImage(image: image)
                    .background(paper)
            } else {
                Color.clear
            }
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(RoundedRectangle(cornerRadius: model.cornerRadius(ofPage: page), style: .continuous))
        .position(x: frame.midX, y: frame.midY)
        .opacity(model.imageOpacity)
        .accessibilityHidden(page != model.index)
        .accessibilityLabel(model.images[page].caption ?? "图")
        .accessibilityIdentifier("image-viewer-image")
    }
}

/// 静态图直接画；GIF 逐帧换，随视图离场停下
private struct PlayableImage: View {
    let image: NSImage
    @State private var frame: CGImage?

    /// 帧间隔写成 0 的 GIF 按浏览器的口径放慢，不空转
    private static let minimumFrameSeconds = 0.02
    private static let fallbackFrameSeconds = 0.1

    var body: some View {
        (frame.map { Image(decorative: $0, scale: 1) } ?? Image(nsImage: image))
            .resizable()
            .interpolation(.high)
            .task(id: ObjectIdentifier(image)) { await play() }
    }

    private func play() async {
        frame = nil
        guard
            let clip = image.representations.first as? NSBitmapImageRep,
            let count = clip.value(forProperty: .frameCount) as? Int, count > 1
        else { return }
        var number = 0
        while !Task.isCancelled {
            clip.setProperty(.currentFrame, withValue: number)
            frame = clip.cgImage
            let seconds = clip.value(forProperty: .currentFrameDuration) as? Double ?? 0
            try? await Task.sleep(for: .seconds(seconds < Self.minimumFrameSeconds ? Self.fallbackFrameSeconds : seconds))
            number = (number + 1) % count
        }
    }
}

// MARK: - 压在图上的控件

private struct ImageViewerChrome: View {
    let model: ImageViewerModel

    var body: some View {
        ZStack {
            loadStatus
            VStack {
                topRow
                Spacer()
                // 放大后让出图的下缘
                if !model.zoom.isZoomed {
                    bottomRow
                }
            }
            .padding(Design.Spacing.lg)
        }
    }

    private var topRow: some View {
        ZStack {
            if let counter = model.counter {
                Text(counter)
                    .font(Design.Font.caption.monospacedDigit())
                    .modifier(ScrimLabel())
                    .accessibilityLabel("第 \(model.index + 1) 张，共 \(model.images.count) 张")
                    .accessibilityIdentifier("image-viewer-counter")
            }
            HStack {
                Button {
                    model.close()
                } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(Design.Palette.ink)
                }
                .glassButtonStyle()
                .modifier(ScrimButton())
                .help("关闭（Esc）")
                .accessibilityLabel("关闭大图")
                .accessibilityIdentifier("image-viewer-close")
                Spacer()
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: Design.Spacing.md) {
            if let caption = model.current.caption {
                Text(caption)
                    .font(Design.Font.body)
                    .lineLimit(Design.Metrics.imageViewerCaptionLineLimit)
                    .multilineTextAlignment(.center)
                    .modifier(ScrimLabel())
                    .accessibilityIdentifier("image-viewer-caption")
            }
            if let link = model.current.link {
                Design.GlassButton("打开链接", prominent: true) { model.followLink() }
                    .modifier(ScrimButton())
                    .help(link.absoluteString)
                    .accessibilityIdentifier("image-viewer-link")
            }
        }
        .frame(maxWidth: Design.Metrics.imageViewerCaptionMaxWidth)
    }

    @ViewBuilder
    private var loadStatus: some View {
        switch model.loads[model.index] {
        case .failed:
            Design.GlassButton("图没加载出来，点一下重试", prominent: true) { model.retry() }
                .modifier(ScrimButton())
                .accessibilityIdentifier("image-viewer-retry")
        case .loading:
            ProgressView()
                .controlSize(.small)
                .padding(Design.Spacing.sm)
                .background(Design.Palette.imageViewerScrim, in: Circle())
                .allowsHitTesting(false)
                .accessibilityLabel("正在取原图")
        case .loaded, nil:
            EmptyView()
        }
    }
}

/// 图上的字：白字压一层黑底，不挡鼠标
private struct ScrimLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Design.Palette.imageViewerText)
            .padding(.horizontal, Design.Spacing.md)
            .padding(.vertical, Design.Spacing.xs)
            .background(
                Design.Palette.imageViewerScrim,
                in: RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous)
            )
            .allowsHitTesting(false)
    }
}

/// 图上的玻璃按钮：玻璃是透的，底下垫同一层黑，压在浅色图上字也看得清
private struct ScrimButton: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Design.Palette.imageViewerScrim, in: Capsule())
    }
}

// MARK: - 鼠标与触控板

private struct ImageViewerEventSurface: NSViewRepresentable {
    let model: ImageViewerModel

    func makeNSView(context _: Context) -> ImageViewerEventView {
        ImageViewerEventView(model: model)
    }

    func updateNSView(_: ImageViewerEventView, context _: Context) {}
}

/// 盖满大图的事件面：点按 / 双击 / 拖动 / 双指滚动 / 捏合。底下的详情一概收不到
final class ImageViewerEventView: NSView {
    private struct Press {
        let start: CGPoint
        let last: CGPoint
        let moved: Bool
    }

    /// 按下后挪动不到这么远仍算点按
    private static let clickSlop: CGFloat = 4

    private let model: ImageViewerModel
    private var press: Press?
    /// 双击的第一下也落在这里才算：点正文图打开大图时，手快的第二下不能变成放大
    private var sawFirstClick = false
    private var swipe = PageSwipe()

    init(model: ImageViewerModel) {
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("只从代码创建")
    }

    override var isFlipped: Bool {
        true
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    private func location(_ event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    override func mouseDown(with event: NSEvent) {
        let point = location(event)
        press = Press(start: point, last: point, moved: false)
        if event.clickCount == 1 {
            sawFirstClick = true
        } else if event.clickCount == 2, sawFirstClick {
            // 双击只管放大缩小，抬手时不再当点按
            press = Press(start: point, last: point, moved: true)
            sawFirstClick = false
            model.toggleZoom(at: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press else { return }
        let point = location(event)
        if press.moved || hypot(point.x - press.start.x, point.y - press.start.y) >= Self.clickSlop {
            self.press = Press(start: press.start, last: point, moved: true)
            model.pan(by: CGSize(width: point.x - press.last.x, height: point.y - press.last.y))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if let press, !press.moved {
            model.click(at: location(event))
        }
        press = nil
    }

    override func scrollWheel(with event: NSEvent) {
        if event.phase.contains(.began) {
            swipe = PageSwipe()
        }
        let step = event.hasPreciseScrollingDeltas ? 1 : Design.Metrics.imageViewerWheelStep
        let delta = CGSize(width: event.scrollingDeltaX * step, height: event.scrollingDeltaY * step)
        if model.zoom.isZoomed {
            model.pan(by: delta)
        } else if !event.phase.isEmpty || !event.momentumPhase.isEmpty {
            let pages = swipe.move(by: delta)
            if pages != 0 {
                model.step(by: pages)
            }
        }
    }

    override func magnify(with event: NSEvent) {
        model.magnify(by: event.magnification, at: location(event))
    }

    // MARK: 光标

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .cursorUpdate],
            owner: self
        ))
    }

    override func cursorUpdate(with _: NSEvent) {
        updateCursor()
    }

    override func mouseMoved(with _: NSEvent) {
        updateCursor()
    }

    private func updateCursor() {
        (model.zoom.isZoomed ? NSCursor.openHand : .arrow).set()
    }
}
