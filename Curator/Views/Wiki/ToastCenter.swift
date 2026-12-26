import AppKit
import Observation
import SwiftUI

// MARK: - 收录结果 toast（独立玻璃浮窗：屏幕下方约 20% 居中，成功/失败带图标）

// 2026-11-21 用户裁决：收录即收面板、默认成功，结果由独立 toast 浮窗告知——
// 不进系统通知；与收录面板同一实现家族（无边框玻璃 NSPanel、非激活不抢焦点），
// 但互不隶属：收录面板的 Task 在面板收起后继续跑，结果写到这里呈现。
// 2026-12-26 用户：「所有的请求, 都应该有 loading 状态」——面板照旧即收、里面不转圈，等网络的这几秒由这里转圈。

@Observable
@MainActor
final class ToastCenter {
    struct Message: Equatable {
        enum Style { case loading, success, failure }
        var style: Style
        var text: String
        var detail: String?
    }

    /// 最近一条结果；nil = 没有。新消息直接覆盖旧消息（不排队）。
    private(set) var message: Message?
    /// 还没做完的，先来的在前
    private var inFlight: [Loading] = []

    private struct Loading {
        let id: UUID
        let text: String
    }

    /// 当前要呈现的一条：有结果先报结果，结果收了、还有没做完的就接着转圈；nil = 收起
    var current: Message? {
        message ?? inFlight.last.map { Message(style: .loading, text: $0.text) }
    }

    func show(_ message: Message) {
        self.message = message
    }

    func dismiss() {
        message = nil
    }

    /// 用户点了一下：结果收起；正在转圈的也收起（事情照做，做完照样报结果）
    func dismissByUser() {
        if message != nil {
            message = nil
        } else {
            inFlight = []
        }
    }

    /// 做这件事的时候转圈；做完、做不成都收
    func whileLoading<Value>(
        _ text: String,
        _ work: @MainActor () async throws -> Value
    ) async rethrows -> Value {
        let id = UUID()
        inFlight += [Loading(id: id, text: text)]
        defer { inFlight.removeAll { $0.id == id } }
        return try await work()
    }
}

@MainActor
final class ToastPanelController {
    /// 成功 2.6s 自动消失；失败 4.5s——要看清原因，也留出选中复制的时间
    private static let successDuration: Double = 2.6
    private static let failureDuration: Double = 4.5

    private let toast: ToastCenter
    private let makeContent: () -> AnyView
    private lazy var panel = makePanel()
    private var dismissTask: Task<Void, Never>?

    init(toast: ToastCenter, makeContent: @escaping () -> AnyView) {
        self.toast = toast
        self.makeContent = makeContent
        observeMessage()
    }

    // MARK: 呈现跟随 ToastCenter.current

    private func observeMessage() {
        withObservationTracking {
            _ = toast.current
        } onChange: { [weak self] in
            // onChange 在属性写入「之前」触发：下一轮主线程再读新值
            Task { @MainActor [weak self] in
                guard let self else { return }
                sync()
                observeMessage()
            }
        }
    }

    private func sync() {
        if let message = toast.current {
            show(message)
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func show(_ message: ToastCenter.Message) {
        dismissTask?.cancel()
        // 每次呈现重建内容视图：消息内容不重用旧状态（与收录面板同一纪律）
        let hosting = NSHostingView(rootView: makeContent())
        hosting.sizingOptions = []
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.setContentSize(size)
        position(size: size)
        // 非激活呈现：toast 只报信，不把 Curator 拽到前台
        panel.orderFrontRegardless()
        // 正在做的不定时收：做完由 whileLoading 收
        guard message.style != .loading else { return }
        let duration = message.style == .failure ? Self.failureDuration : Self.successDuration
        dismissTask = Task { [weak toast] in
            try? await Task.sleep(for: .seconds(duration))
            toast?.dismiss()
        }
    }

    /// 鼠标所在屏幕、水平居中、垂直中心落在可见区下沿上方约 20% 处
    /// （与收录面板的顶部定位同一族：一个在上方收输入，一个在下方报结果）
    private func position(size: NSSize) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let centerY = visible.minY + visible.height * Design.Metrics.toastBottomRatio
        panel.setFrameOrigin(NSPoint(
            x: visible.midX - size.width / 2,
            y: centerY - size.height / 2
        ))
    }

    private func makePanel() -> ToastNSPanel {
        let panel = ToastNSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 40),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        // 窗口本身全透明，形状与玻璃由 SwiftUI 内容画（同收录面板）
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.onDismiss = { [weak toast] in
            toast?.dismissByUser()
        }
        return panel
    }
}

// MARK: - toast 窗口：不成为 key，点按即关

final class ToastNSPanel: NSPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        onDismiss?()
    }
}

// MARK: - toast 内容（玻璃底 + 转圈 / 成功 / 失败图标 + 一行文本，可带一行次级说明）

struct WikiToastView: View {
    @Environment(ToastCenter.self) private var toast

    var body: some View {
        if let message = toast.current {
            HStack(spacing: Design.Spacing.md) {
                symbol(message.style)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(message.text)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let detail = message.detail {
                        Text(detail)
                            .font(Design.Font.captureHint)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .padding(.horizontal, Design.Spacing.lg)
            .padding(.vertical, Design.Spacing.md)
            .modifier(CapturePanelGlass())
            .contentShape(Rectangle())
            .onTapGesture { toast.dismissByUser() }
            .accessibilityIdentifier("wiki-capture-toast")
        }
    }

    @ViewBuilder
    private func symbol(_ style: ToastCenter.Message.Style) -> some View {
        switch style {
        case .loading:
            ProgressView().controlSize(.small)
        case .success:
            icon("checkmark.circle.fill", color: Design.Palette.statusUsing)
        case .failure:
            icon("exclamationmark.triangle.fill", color: Design.Palette.danger)
        }
    }

    private func icon(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(color)
    }
}
