import AppKit
import SwiftUI

// MARK: - 最小收录浮层（所有收录入口的统一落点，剪贴板 URL 自动预填）

//
// 单输入框：粘贴 URL 或直接命名（技术栈等）。↩ 收下，⌥↩ 连续收下，Esc 取消。
// 类型识别、元数据抓取、判重全部自动——没有可填的字段。
// 观感：raised 输入面 + 琥珀焦点环；按钮 40pt；错误一律走 danger 令牌。

struct WikiQuickCaptureView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(WikiCaptureService.self) private var captureService
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var errorText: String?
    @State private var isSubmitting = false
    /// 连续收录模式下的就地成功反馈（非连续模式直接关浮层，不提示）
    @State private var lastCaptured: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.xl) {
            header
            field
            footer
        }
        .padding(Design.Spacing.xl)
        .frame(width: Design.Metrics.captureWidth)
        .background(Design.Palette.background)
        .onAppear {
            text = quickCapture.seed
            focused = true
            if !quickCapture.seed.isEmpty {
                // 预填全选：直接打字即整体替换，↩ 则原样收下
                DispatchQueue.main.async {
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                }
            }
        }
    }

    // MARK: 标题 / 输入 / 动作

    private var header: some View {
        VStack(alignment: .leading, spacing: Design.Metrics.captureHeaderSpacing) {
            Text("收录")
                .font(Design.Font.sheetTitle)
                .foregroundStyle(Design.Palette.ink)
            Text("粘贴链接，或输入名称；类型自动识别，收下后先进入待整理。")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: "link")
                    .font(.system(size: Design.Metrics.searchIconSize))
                    .foregroundStyle(focused ? Design.Palette.accent : Design.Palette.inkTertiary)
                TextField("粘贴 URL，或输入名称（如技术栈）", text: $text)
                    .font(Design.Font.bodyLarge)
                    .textFieldStyle(.plain)
                    .foregroundStyle(Design.Palette.ink)
                    .tint(Design.Palette.accent)
                    .focused($focused)
                    .onSubmit { submit(continuous: false) }
                    .accessibilityLabel("收录内容")
                    .accessibilityIdentifier("wiki-quick-capture-field")
                if isSubmitting {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Design.Palette.accent)
                }
            }
            .padding(.horizontal, Design.Spacing.md)
            .frame(height: Design.Metrics.captureFieldHeight)
            .background(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .fill(Design.Palette.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .stroke(
                        focused ? Design.Palette.focus : Design.Palette.hairlineStrong,
                        lineWidth: focused ? Design.Metrics.focusRingWidth : Design.Metrics.hairlineWidth
                    )
            )

            if !trimmed.isEmpty {
                Text(interpretation)
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            if let lastCaptured {
                Label(lastCaptured, systemImage: "checkmark")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.statusUsing)
                    .lineLimit(1)
            }

            if let errorText {
                errorBox(errorText)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Design.Spacing.sm) {
            Text("↩ 收下 · ⌥↩ 连续 · Esc 取消")
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: Design.Spacing.sm)
            Button("取消") { dismiss() }
                .buttonStyle(Design.SecondaryButtonStyle(height: Design.Metrics.buttonHeightLarge))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("wiki-quick-capture-cancel")
            Button {
                submit(continuous: false)
            } label: {
                Text("收录")
                    .frame(minWidth: Design.Metrics.captureButtonMinWidth)
            }
            .buttonStyle(Design.PrimaryButtonStyle(height: Design.Metrics.buttonHeightLarge))
            .keyboardShortcut(.defaultAction)
            .disabled(trimmed.isEmpty || isSubmitting)
            .accessibilityIdentifier("wiki-quick-capture-submit")
        }
        .background(continuousShortcut)
    }

    private var continuousShortcut: some View {
        Button("连续收录") { submit(continuous: true) }
            .keyboardShortcut(.return, modifiers: .option)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private func errorBox(_ message: String) -> some View {
        HStack(alignment: .top, spacing: Design.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: Design.Metrics.rowIconSize))
                .foregroundStyle(Design.Palette.danger)
            Text(message)
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.errorText)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Design.Metrics.captureErrorPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .fill(Design.Palette.errorBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .stroke(Design.Palette.errorBorder, lineWidth: Design.Metrics.hairlineWidth)
        )
        .accessibilityIdentifier("wiki-quick-capture-error")
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 实时显示输入会被怎样解释：链接（含裸域名补 https）还是按名称手录
    private var interpretation: String {
        if let url = URLFixup.httpsURL(from: text) {
            return "→ 收录为链接 \(url.absoluteString)"
        }
        return "→ 按名称手录"
    }

    private func submit(continuous: Bool) {
        let value = trimmed
        guard !value.isEmpty, !isSubmitting else { return }
        isSubmitting = true
        errorText = nil
        Task {
            defer { isSubmitting = false }
            do {
                let resolvedURL = URLFixup.httpsURL(from: value)
                let payload = if let resolvedURL {
                    CapturePayload(source: .url, value: resolvedURL.absoluteString)
                } else {
                    CapturePayload(source: .name, value: value)
                }
                switch try await captureService.submit(payload) {
                case let .created(item, degraded):
                    // 非连续模式直接关浮层（待整理角标 +1 即反馈）；连续模式就地亮一行 ✓
                    if continuous {
                        lastCaptured = degraded
                            ? "已收下《\(item.title)》· 标题未抓到"
                            : "已收下《\(item.title)》"
                    }
                case let .existing(item):
                    revealExisting(item)
                }
                if continuous {
                    text = ""
                    focused = true
                } else {
                    dismiss()
                }
            } catch {
                errorText = "收录失败：\(error.localizedDescription)"
            }
        }
    }

    /// 已在库：关浮层直接选中该条；被当前筛选挡住时先回「全部」。
    private func revealExisting(_ item: WikiItem) {
        dismiss()
        library.scope = .all
        if !library.filtered.contains(where: { $0.id == item.id }) {
            library.query = ""
        }
        library.selectedID = item.id
    }
}
