import AppKit
import Combine
import Observation
import SwiftUI

// MARK: - 快捷收录玻璃面板（Spotlight 式：浮在任何应用之上，不拉起主窗口）

//
// 2026-11-16 用户裁决：⌘⇧C 是全局热键，多在浏览器里随手按——收录不该把 Curator 拽到前台。
// - 非激活面板（nonactivatingPanel）：能成为 key 接收输入，但不激活应用，收完你仍在原应用；
// - 不依附主窗口：没有窗口（关掉 / 无窗口启动）时照样可用；
// - 失去焦点（点到别处）即收起，Esc 收起；
// - 每次呈现重建内容视图：输入、错误、连续收录反馈都从干净状态开始；
// - 尺寸在呈现时按内容量一次、此后固定：反馈行恒为一行，内容高度不变。
//   （不用 preferredContentSize 跟随 + 重写 setFrame——两者在布局期互相改窗口尺寸，
//   AppKit 判为约束更新死循环直接 abort，2026-11-16 实测闪退）
// 2026-11-21 用户裁决：面板可拖动（isMovableByWindowBackground）且记住位置——
// 拖动落点存 UserDefaults，下次呈现恢复；屏幕布局变化导致落点出界时回 Spotlight 定位。

@MainActor
final class QuickCapturePanelController {
    /// 拖动位置持久化键（存左上角点：x 原样，y 是 AppKit 坐标系顶边）
    private static let positionXKey = "curator.quick-capture.panel.x"
    private static let positionYKey = "curator.quick-capture.panel.y"

    private let quickCapture: QuickCaptureCenter
    private let makeContent: () -> AnyView
    private lazy var panel = makePanel()
    private var bag = Set<AnyCancellable>()

    init(quickCapture: QuickCaptureCenter, makeContent: @escaping () -> AnyView) {
        self.quickCapture = quickCapture
        self.makeContent = makeContent
        observePresentation()
    }

    // MARK: 呈现跟随 QuickCaptureCenter.isPresented

    private func observePresentation() {
        withObservationTracking {
            _ = quickCapture.isPresented
        } onChange: { [weak self] in
            // onChange 在属性写入「之前」触发：下一轮主线程再读新值
            Task { @MainActor [weak self] in
                guard let self else { return }
                sync()
                observePresentation()
            }
        }
    }

    private func sync() {
        if quickCapture.isPresented {
            show()
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func show() {
        let hosting = NSHostingView(rootView: makeContent())
        // 不让 SwiftUI 反向驱动窗口尺寸：只在这里量一次
        hosting.sizingOptions = []
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.setContentSize(size)
        position()
        panel.makeKeyAndOrderFront(nil)
        // 上屏并成为 key 之后再要焦点：此时输入框已在 key 窗口里
        quickCapture.requestFocus()
    }

    /// 鼠标所在屏幕，水平居中、顶边落在可见区上沿下方约 1/4 处（Spotlight 的位置）；
    /// 用户拖动过则优先恢复上次落点（出屏回默认，防拔显示器后面板飞出屏幕）
    private func position() {
        if let saved = Self.savedTopLeft(), Self.isRestorable(saved, panelSize: panel.frame.size) {
            panel.setFrameTopLeftPoint(saved)
            return
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else {
            panel.center()
            return
        }
        let size = panel.frame.size
        let top = visible.maxY - visible.height * Design.Metrics.capturePanelTopRatio
        panel.setFrameTopLeftPoint(NSPoint(x: visible.midX - size.width / 2, y: top))
    }

    // MARK: 拖动位置持久化

    private static func savedTopLeft() -> NSPoint? {
        guard UserDefaults.standard.object(forKey: positionXKey) != nil,
              UserDefaults.standard.object(forKey: positionYKey) != nil
        else { return nil }
        let x = UserDefaults.standard.double(forKey: positionXKey)
        let y = UserDefaults.standard.double(forKey: positionYKey)
        guard !x.isNaN, !y.isNaN else { return nil }
        return NSPoint(x: x, y: y)
    }

    /// 恢复防御（qiaomu 同款思路）：保存点附近仍落在某块屏的可见区内才恢复
    private static func isRestorable(_ point: NSPoint, panelSize: NSSize) -> Bool {
        NSScreen.screens.contains { screen in
            screen.visibleFrame
                .insetBy(dx: -panelSize.width, dy: 0)
                .contains(NSPoint(x: point.x + 20, y: point.y))
        }
    }

    private func makePanel() -> QuickCaptureNSPanel {
        let panel = QuickCaptureNSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Design.Metrics.capturePanelWidth, height: 1),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        // 窗口本身全透明，形状与玻璃由 SwiftUI 内容画；阴影跟随内容轮廓
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.onDismiss = { [weak self] in
            self?.quickCapture.dismiss()
        }
        // 拖动落点持久化：记左上角（y 用 AppKit 顶边坐标），下次呈现恢复
        NotificationCenter.default
            .publisher(for: NSWindow.didMoveNotification, object: panel)
            .receive(on: DispatchQueue.main)
            .sink { [weak panel] _ in
                guard let panel else { return }
                UserDefaults.standard.set(Double(panel.frame.origin.x), forKey: Self.positionXKey)
                UserDefaults.standard.set(Double(panel.frame.maxY), forKey: Self.positionYKey)
            }
            .store(in: &bag)
        return panel
    }
}

// MARK: - 面板窗口：无边框也可成为 key、Esc / 失焦即收起

final class QuickCaptureNSPanel: NSPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible {
            onDismiss?()
        }
    }
}

// MARK: - 玻璃底（macOS 26 Liquid Glass；更早系统退回系统模糊材质）

struct CapturePanelGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Design.Radius.capturePanel, style: .continuous)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.separator, lineWidth: Design.Metrics.hairlineWidth))
        }
    }
}
