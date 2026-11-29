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

struct ToolbarSearchField: View {
    @Environment(WikiLibrary.self) private var library

    /// 栏窄时允许收成放大镜（详情栏量宽度后传入；网格模式恒为 false）
    let collapsible: Bool

    @FocusState private var focused: Bool
    @State private var expanded = false

    private var showsField: Bool {
        !collapsible || expanded || focused || !library.query.isEmpty
    }

    private var query: Binding<String> {
        Binding(get: { library.query }, set: { library.query = $0 })
    }

    var body: some View {
        Group {
            if showsField {
                field
            } else {
                collapsedButton
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .curatorFocusSearch)) { _ in
            focusField()
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused, library.query.isEmpty {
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
            TextField("搜索标题、正文、标签或链接", text: query)
                .textFieldStyle(.plain)
                .font(Design.Font.body)
                .focused($focused)
                .onExitCommand {
                    library.query = ""
                    focused = false
                }
                .accessibilityLabel("搜索")
                .accessibilityIdentifier("wiki-search-field")
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("清除搜索")
                .accessibilityLabel("清除搜索")
                .accessibilityIdentifier("wiki-search-clear")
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
        .help("搜索标题、正文、标签或链接（⌘F）")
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

    /// 先展开再聚焦：收起态下输入框还不在视图树里，同一拍设焦点会落空
    private func focusField() {
        expanded = true
        Task { @MainActor in
            focused = true
        }
    }
}
