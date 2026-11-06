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
        .toolbar {
            ToolbarItemGroup {
                CuratorMark()
                    .frame(width: 15, height: 12)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("wiki-curator-mark")
                Button {
                    openQuickCapture()
                } label: {
                    Label("收录", systemImage: "plus.circle.fill")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .help("打开快捷收录浮层，剪贴板链接自动预填")
                .accessibilityIdentifier("wiki-add-button")
            }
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
        .overlay(alignment: .top) {
            if let message = toast.message {
                Text(message)
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("wiki-toast")
            }
        }
        .animation(.easeOut(duration: 0.2), value: toast.message)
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

    // MARK: 收录入口

    /// 工具栏「＋收录」/ ⌘⇧C：永远开最小浮层——剪贴板链接由 requestBegin 预填，
    /// 可全选替换、可 Esc 取消，不再按剪贴板静默直收（行为恒定可见）。
    private func openQuickCapture() {
        quickCapture.requestBegin()
    }

    /// 拖拽投放（URL 优先、图片次之；全失败 toast 报原因）。
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard WikiDropSupport.accepts(providers: providers) else { return false }
        Task {
            guard let payload = await WikiDropSupport.loadPayload(from: providers) else {
                toast.show("无法识别拖入的内容")
                return
            }
            do {
                switch try await captureService.submit(payload) {
                case let .created(item, degraded):
                    toast.show(degraded
                        ? "已收下《\(item.title)》，未获取到网页标题（可在详情就地改）"
                        : "已收下 → 待整理（\(library.inboxCount)）· 《\(item.title)》")
                case let .existing(item):
                    toast.show("已在库：《\(item.title)》")
                    library.selectedID = item.id
                }
            } catch {
                toast.show("收录失败：\(error)")
            }
        }
        return true
    }
}

// MARK: - 场景级快捷键（⌘F / ↩）

/// 零尺寸快捷键承载；与收录按钮的快捷键不重叠。
private struct SceneKeyboardShortcuts: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener
    @FocusState.Binding var searchFocused: Bool
    @State private var monitor: Any?

    var body: some View {
        Group {
            catcher("聚焦搜索（⌘F）", key: "f", modifiers: .command) {
                searchFocused = true
            }
            catcher("打开选中条目原链接（↩）", key: .return, modifiers: []) {
                if let url = library.selection?.url.flatMap(URL.init(string:)) {
                    linkOpener.open(url)
                }
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .onAppear { installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
    }

    private func installKeyMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if searchFocused {
                return event
            }
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty else { return event }
            switch event.charactersIgnoringModifiers {
            case "\u{F700}": // ↑
                library.moveSelection(by: -1)
                return nil
            case "\u{F701}": // ↓
                library.moveSelection(by: 1)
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
