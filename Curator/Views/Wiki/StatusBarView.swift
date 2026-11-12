import SwiftUI

// MARK: - 底部状态栏（左 mono 读出 + 右 kbd 提示）

//
// 最底一条细栏，发丝线分隔：左「范围 · 共 n 条 · 选中 1」，右常驻键盘提示。
// 数据全部来自 WikiLibrary 现成状态，无新状态源；高度/间距/键帽全部走 Design。

struct StatusBarView: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        HStack(spacing: Design.Spacing.sm) {
            Image(systemName: scopeSymbol)
                .font(.system(size: Design.Metrics.statusBarIconSize))
                .foregroundStyle(Design.Palette.inkTertiary)
            Text("\(scopeLabel) · 共 \(library.filtered.count) 条")
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkSecondary)
                .lineLimit(1)
            if library.selectedID != nil {
                Text("· 选中 1")
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.accent)
                    .lineLimit(1)
            }
            Spacer(minLength: Design.Spacing.sm)
            HStack(spacing: Design.Spacing.md) {
                hint("⌘⇧C", "收录")
                hint("⌘F", "搜索")
                hint("↑↓", "选择")
                hint("↵", "打开")
                hint("⌘⌫", "删除")
            }
        }
        .padding(.horizontal, Design.Metrics.statusBarHorizontalPadding)
        .frame(height: Design.Metrics.statusBarHeight)
        .frame(maxWidth: .infinity)
        .background(Design.Palette.sidebar)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(height: Design.Metrics.hairlineWidth)
        }
        .accessibilityIdentifier("wiki-status-bar")
    }

    private func hint(_ key: String, _ action: String) -> some View {
        HStack(spacing: Design.Metrics.keyCapGap) {
            Text(key)
                .font(Design.Font.monoCaption.weight(.semibold))
                .foregroundStyle(Design.Palette.inkSecondary)
                .padding(.horizontal, Design.Metrics.keyCapHorizontalPadding)
                .padding(.vertical, Design.Metrics.keyCapVerticalPadding)
                .background(
                    RoundedRectangle(cornerRadius: Design.Metrics.keyCapRadius, style: .continuous)
                        .fill(Design.Palette.raised)
                )
            Text(action)
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkTertiary)
        }
        .lineLimit(1)
        .fixedSize()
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
        case let .directory(path): path.isEmpty ? "根目录" : path
        case let .tag(tag): "#\(tag)"
        }
    }
}
