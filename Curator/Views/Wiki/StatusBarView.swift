import SwiftUI

// MARK: - 底部状态栏（B 精密暗色 · 左 mono 读出 + 右 kbd 提示）

//
// v7 §5.3 规格：最底一条细栏，左「范围 · 共 n 条 · 选中 1」，右 ⌘⇧C/⌘F/⌫/↩ 常驻提示。
// 数据全部来自 WikiLibrary 现成状态，无新状态源。

struct StatusBarView: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: scopeSymbol)
                .font(.system(size: 10))
                .foregroundStyle(Design.Palette.inkTertiary)
            Text("\(scopeLabel) · 共 \(library.filtered.count) 条")
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkSecondary)
            if library.selectedID != nil {
                Text("· 选中 1")
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.accent)
            }
            Spacer(minLength: 0)
            hint("⌘⇧C", "收录")
            hint("⌘F", "搜索")
            hint("↑↓", "选择")
            hint("↵", "打开")
            hint("⌘⌫", "删除")
        }
        .padding(.horizontal, 12)
        .frame(height: Design.Metrics.statusBarHeight)
        .frame(maxWidth: .infinity)
        .background(Design.Palette.sidebar)
        .overlay(alignment: .top) {
            Rectangle().fill(Design.Palette.hairline).frame(height: 1)
        }
        .accessibilityIdentifier("wiki-status-bar")
    }

    private func hint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(Design.Font.monoCaption.weight(.semibold))
                .foregroundStyle(Design.Palette.inkSecondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Design.Palette.raised, in: RoundedRectangle(cornerRadius: 3))
            Text(action)
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkTertiary)
        }
    }

    private var scopeSymbol: String {
        switch library.scope {
        case .all: "tray.full"
        case .starred: "star.fill"
        case .inbox: "tray.and.arrow.down.fill"
        case .directory: "folder"
        case .tag: "tag"
        }
    }

    private var scopeLabel: String {
        switch library.scope {
        case .all: "全部"
        case .starred: "星标"
        case .inbox: "待整理"
        case let .directory(path): path
        case let .tag(tag): "#\(tag)"
        }
    }
}
