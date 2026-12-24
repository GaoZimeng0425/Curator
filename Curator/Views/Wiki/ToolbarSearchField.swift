import SwiftUI

// MARK: - 工具栏搜索框（自绘，取代系统 .searchable）

//
// 2026-11-26 用户裁决（requirements §5.0 P6）：打开 / 更多 / ＋ 要紧挨搜索框。系统 .searchable 的搜索框前
// 自带一段弹性空隙，任何弹性间隔都和它平分剩余空间，按钮只会停在详情段正中（11-26 探针实测 7 种写法），
// 所以换成自绘的普通工具栏条目，排在同一簇最右。
//
// 要保住系统搜索框的行为：⌘F 聚焦（菜单栏发 curatorFocusSearch）、有字时出清除按钮、Esc 清空并失焦、
// 占位文字不变；栏窄时（collapsible）收成放大镜按钮，点开展开并聚焦，失焦且没字时再收回去。
// macOS 26+ 工具栏条目自带玻璃底，这里不再画底；更早系统自己画一层圆角底。
//
// 2026-12-02 用户：「加个快捷键, cmd+f 聚焦搜索框」——库里这个框的 ⌘F 一直通着（菜单「编辑 › 搜索」），
// 三个来源目录却没有搜索框。同一个组件给来源目录也挂一个（筛当前清单）：两种用法，搜的文本不同，
// ⌘F 走同一个通知，哪个在屏上就聚焦哪个。
//
// 同日用户实测「点击了 cmd+f, 右上角搜索没聚焦」。取证（辅助功能接口）：菜单项「搜索 ⌘F」在、是启用的，
// 触发它之后焦点仍停在侧栏的目录列表上——也就是通知到了，但 SwiftUI 的 @FocusState 没有让窗口换第一响应者。
// 工具栏条目不在窗口的内容视图层级里，@FocusState 在这种位置上靠不住。所以聚焦同时走 AppKit：
// 找到这个工具栏条目里承载输入框的 NSTextField，直接让窗口把它设成第一响应者（SearchFieldFocusBridge）。

struct ToolbarSearchField: View {
    @Environment(WikiLibrary.self) private var library

    /// 搜的是什么：nil = 库里的条目（读 library.query）；否则是调用方给的另一份文本（来源目录的清单搜索）
    private let customText: Binding<String>?
    private let placeholder: String
    private let accessibilityID: String
    /// 栏窄时允许收成放大镜（详情栏量宽度后传入；网格模式恒为 false）
    let collapsible: Bool

    @FocusState private var focused: Bool
    @State private var expanded = false
    /// AppKit 侧的聚焦抓手（见文件头 2026-12-02 一段）
    @State private var focusBridge = SearchFieldFocusBridge()

    /// 库里的搜索框（列表模式的详情栏 / 网格工具栏）
    init(collapsible: Bool) {
        customText = nil
        placeholder = "搜索标题、正文、标签或链接"
        accessibilityID = "wiki-search-field"
        self.collapsible = collapsible
    }

    /// 来源目录的搜索框：筛当前清单。来源目录是全宽网格，不收起
    init(text: Binding<String>, placeholder: String, accessibilityID: String) {
        customText = text
        self.placeholder = placeholder
        self.accessibilityID = accessibilityID
        collapsible = false
    }

    private var showsField: Bool {
        !collapsible || expanded || focused || !query.wrappedValue.isEmpty
    }

    private var query: Binding<String> {
        customText ?? Binding(get: { library.query }, set: { library.query = $0 })
    }

    /// 清除按钮的标识：库里的沿用原来的 wiki-search-clear，别处按搜索框的标识加后缀
    private var clearID: String {
        accessibilityID == "wiki-search-field" ? "wiki-search-clear" : "\(accessibilityID)-clear"
    }

    var body: some View {
        Group {
            if showsField {
                field
            } else {
                collapsedButton
            }
        }
        // 抓手常驻（收起态也在）：它只负责在同一个工具栏条目里找到输入框，不占地方
        .background(SearchFieldFocusBridgeView(bridge: focusBridge))
        .onReceive(NotificationCenter.default.publisher(for: .curatorFocusSearch)) { _ in
            focusField()
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused, query.wrappedValue.isEmpty {
                expanded = false
            }
        }
    }

    private var field: some View {
        HStack(spacing: Design.Spacing.xs + 2) {
            Image(systemName: "magnifyingglass")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkTertiary)
                .accessibilityHidden(true)
            TextField(placeholder, text: query)
                .textFieldStyle(.plain)
                .font(Design.Font.body)
                .focused($focused)
                .onExitCommand {
                    query.wrappedValue = ""
                    focused = false
                }
                .accessibilityLabel("搜索")
                .accessibilityIdentifier(accessibilityID)
            if !query.wrappedValue.isEmpty {
                Button {
                    query.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("清除搜索")
                .accessibilityLabel("清除搜索")
                .accessibilityIdentifier(clearID)
            }
        }
        .padding(.horizontal, Design.Spacing.sm)
        .frame(width: Design.Metrics.searchFieldWidth, height: Design.Metrics.searchFieldHeight)
        .background(legacyBackground)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private var collapsedButton: some View {
        Button {
            focusField()
        } label: {
            Label("搜索", systemImage: "magnifyingglass")
        }
        .help("\(placeholder)（⌘F）")
        .accessibilityIdentifier("wiki-search-expand")
    }

    @ViewBuilder
    private var legacyBackground: some View {
        if #available(macOS 26.0, *) {
            Color.clear
        } else {
            RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                .fill(.quaternary)
        }
    }

    /// 先展开再聚焦：收起态下输入框还不在视图树里，同一拍设焦点会落空。
    /// SwiftUI 的焦点状态照旧设；真正把键盘焦点交出去的是 AppKit 那一侧（抓手会在输入框挂上之前隔一拍重试）
    private func focusField() {
        expanded = true
        Task { @MainActor in
            focused = true
            focusBridge.focus()
        }
    }
}

// MARK: - 聚焦的 AppKit 侧抓手

/// 持有那个零尺寸的桥接视图，替搜索框把第一响应者交给同一个工具栏条目里的输入框
final class SearchFieldFocusBridge {
    fileprivate weak var view: SearchFieldAnchorView?

    /// 成了就停；收起态刚展开时输入框可能还没挂上，隔一拍再试（最多三次）
    func focus(attempt: Int = 0) {
        if view?.focusTextField() == true {
            return
        }
        guard attempt < 3 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            self.focus(attempt: attempt + 1)
        }
    }
}

private struct SearchFieldFocusBridgeView: NSViewRepresentable {
    let bridge: SearchFieldFocusBridge

    func makeNSView(context: Context) -> SearchFieldAnchorView {
        let view = SearchFieldAnchorView()
        bridge.view = view
        return view
    }

    func updateNSView(_ view: SearchFieldAnchorView, context: Context) {
        bridge.view = view
    }
}

/// 零尺寸的锚点视图：从它往上找到第一个子树里含 NSTextField 的祖先（也就是这个工具栏条目的宿主视图），
/// 再往下找到承载 SwiftUI TextField 的那个 NSTextField。到窗口的内容视图还没找到就停，不往别的条目里摸
final class SearchFieldAnchorView: NSView {
    func focusTextField() -> Bool {
        var ancestor = superview
        while let current = ancestor {
            if let field = current.firstDescendant(of: NSTextField.self) {
                guard let window = field.window, window.makeFirstResponder(field) else { return false }
                // 已经有字就全选：接着输就是替换（系统查找框同款）
                if !field.stringValue.isEmpty {
                    field.selectText(nil)
                }
                return true
            }
            if current === window?.contentView {
                break
            }
            ancestor = current.superview
        }
        return false
    }
}

private extension NSView {
    /// 广度优先找第一个该类型的后代
    func firstDescendant<T: NSView>(of type: T.Type) -> T? {
        var queue = subviews
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let match = view as? T {
                return match
            }
            queue.append(contentsOf: view.subviews)
        }
        return nil
    }
}
