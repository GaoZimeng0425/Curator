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

    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationSplitView {
            WikiSidebarView()
        } content: {
            WikiListView(searchFocused: $searchFocused)
        } detail: {
            WikiDetailView()
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    addCurrentClipboard()
                } label: {
                    Label("收录", systemImage: "plus.circle.fill")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .help("剪贴板有链接则直接收下，否则打开快捷收录")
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

    /// 工具栏「＋收录」/ ⌘⇧C：剪贴板是 http(s) 链接 → 直接收下零字段；否则开最小浮层。
    private func addCurrentClipboard() {
        if let url = ClipboardReader.likelyURL() {
            Task {
                await captureURL(url)
            }
        } else {
            quickCapture.requestBegin()
        }
    }

    private func captureURL(_ urlString: String) async {
        do {
            let payload = CapturePayload(source: .url, value: urlString)
            switch try await captureService.submit(payload) {
            case let .created(item, degraded):
                toast.show(degraded
                    ? "已收下《\(item.title)》，未获取到网页标题（可在详情就地改）"
                    : "已收下 → 待整理（\(library.inboxCount)）· 《\(item.title)》")
            case let .existing(item):
                toast.show("已在库：《\(item.title)》")
            }
        } catch {
            toast.show("收录失败：\(error)")
        }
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
