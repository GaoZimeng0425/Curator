import AppKit
import SwiftUI

// MARK: - 三栏 Wiki（主界面唯一形态）

//
// 侧栏（目录树/星标/待整理/标签） | 条目列表 | Markdown 预览（可编辑）
// 外部存储变更（agent 归位）通过 2s 轮询 + 窗口激活刷新拉齐。

struct WikiSceneView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(WikiCaptureService.self) private var captureService
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(ToastCenter.self) private var toast
    @Environment(\.linkOpener) private var linkOpener
    @AppStorage("design.density") private var densityRaw = Design.Density.regular.rawValue

    @FocusState private var searchFocused: Bool

    private var density: Design.Density {
        Design.Density.resolve(densityRaw)
    }

    var body: some View {
        VStack(spacing: 0) {
            mainSplit
            StatusBarView()
        }
        .preferredColorScheme(.dark)
    }

    private var mainSplit: some View {
        NavigationSplitView {
            WikiSidebarView()
        } content: {
            WikiListView(searchFocused: $searchFocused)
        } detail: {
            WikiDetailView()
        }
        .onDrop(of: [.url, .image], isTargeted: nil) { providers in
            handleDrop(providers)
        }
        .sheet(isPresented: Binding(
            get: { quickCapture.isPresented },
            set: { quickCapture.isPresented = $0 }
        )) {
            WikiQuickCaptureView()
        }
        .overlay(alignment: .bottomTrailing) {
            if let message = toast.message {
                ToastView(message: message, kind: toast.kind)
                    .padding(Design.Spacing.lg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(Design.Motion.toast, value: toast.message)
        .animation(Design.Motion.toast, value: toast.kind)
        .background(SceneKeyboardShortcuts(searchFocused: $searchFocused))
        .environment(\.designDensity, density)
        .task {
            // 首帧后再注入全量数据：避免 NSTableView 在初始布局期被重入更新
            try? await Task.sleep(for: .milliseconds(150))
            library.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                library.refresh()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            library.refresh()
        }
        .accessibilityIdentifier("wiki-scene")
    }

    /// 拖拽投放（URL 优先、图片次之；全失败 toast 报原因）。
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard WikiDropSupport.accepts(providers: providers) else { return false }
        Task {
            guard let payload = await WikiDropSupport.loadPayload(from: providers) else {
                toast.show("无法识别拖入的内容", kind: .error)
                return
            }
            do {
                switch try await captureService.submit(payload) {
                case let .created(item, degraded):
                    toast.show(degraded
                        ? "已收下《\(item.title)》· 标题未抓到"
                        : "已收下《\(item.title)》")
                case let .existing(item):
                    toast.show("已在库《\(item.title)》", kind: .info)
                    library.selectedID = item.id
                }
            } catch {
                toast.show("收录失败：\(error)", kind: .error)
            }
        }
        return true
    }
}

// MARK: - 场景级快捷键（⌘F / ↩ / ↑↓）

/// 零尺寸快捷键承载；与收录按钮的快捷键不重叠。
/// ↑↓ 走 NSEvent 本地 monitor（D1a：不占焦点，鼠标点击不被吞）；
/// 文本框编辑中一律放行，保证光标移动/回车换行照常。
private struct SceneKeyboardShortcuts: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @FocusState.Binding var searchFocused: Bool
    @State private var monitor: Any?

    var body: some View {
        catcher("聚焦搜索（⌘F）", key: "f", modifiers: .command) {
            searchFocused = true
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .onAppear { installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
    }

    private func installKeyMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let hasModifiers = !event.modifierFlags.isDisjoint(with: .deviceIndependentFlagsMask)
            guard !quickCapture.isPresented, !searchFocused, !isTextEditing, !hasModifiers else { return event }
            switch event.charactersIgnoringModifiers {
            case "\u{F700}": // ↑
                library.moveSelection(by: -1)
                return nil
            case "\u{F701}": // ↓
                library.moveSelection(by: 1)
                return nil
            case "\r": // ↩
                guard let url = library.selection?.url.flatMap(URL.init(string:)) else { return event }
                linkOpener.open(url)
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// 当前键盘焦点是否落在可编辑文本上：放行方向键与回车，避免抢走编辑操作。
    private var isTextEditing: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func catcher(
        _ label: String,
        key: KeyEquivalent,
        modifiers: EventModifiers,
        action: @escaping () -> Void
    ) -> some View {
        Button(label, action: action)
            .keyboardShortcut(key, modifiers: modifiers)
            .hidden()
    }
}
