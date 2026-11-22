import AppKit
import SwiftUI

// MARK: - 快捷收录面板内容（所有收录入口的统一落点，剪贴板 URL 自动预填）

//
// 单输入框：粘贴 URL 或直接命名（技术栈等）。↩ 收下，⌥↩ 连续收下，Esc / 点别处收起。
// 类型识别、元数据抓取、判重全部自动——没有可填的字段。
// 观感（2026-11-16）：Spotlight 式玻璃面板（QuickCapturePanel 承载）——大号无框输入行，
// 下面一行次级灰反馈 + 系统强调按钮；不画描边盒、不用等宽小字。

struct WikiQuickCaptureView: View {
    @Environment(WikiCaptureService.self) private var captureService
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(ToastCenter.self) private var toastCenter

    @State private var text = ""
    @State private var errorText: String?
    @State private var isSubmitting = false
    /// 连续收录模式下的就地反馈（非连续模式面板即收，结果走独立 toast）
    @State private var lastCaptured: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            field
            footer
        }
        .padding(.horizontal, Design.Metrics.capturePanelPadding)
        .padding(.vertical, Design.Spacing.lg)
        .frame(width: Design.Metrics.capturePanelWidth)
        .modifier(CapturePanelGlass())
        .background(continuousShortcut)
        .onAppear {
            text = quickCapture.seed
        }
        .onChange(of: quickCapture.focusRequest) {
            focused = true
            if !quickCapture.seed.isEmpty {
                // 预填全选：直接打字即整体替换，↩ 则原样收下（等焦点落定后再全选）
                DispatchQueue.main.async {
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                }
            }
        }
        .accessibilityIdentifier("wiki-quick-capture")
    }

    // MARK: 输入行 / 反馈行

    private var field: some View {
        HStack(spacing: Design.Spacing.md) {
            Image(systemName: resolvedURL == nil && !trimmed.isEmpty ? "textformat" : "link")
                .font(.system(size: Design.Metrics.captureIconSize, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: Design.Metrics.captureIconWidth)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            TextField("粘贴链接，或输入名称收录", text: $text)
                .font(Design.Font.captureField)
                .textFieldStyle(.plain)
                // 固定行高：聚焦时系统换上编辑器视图，行高与未聚焦不同，不固定占位文字会跳
                .frame(height: Design.Metrics.captureFieldLineHeight)
                .focused($focused)
                .onSubmit { submit(continuous: false) }
                // 改了输入，旧的错误就不再对应当前内容
                .onChange(of: text) { errorText = nil }
                .accessibilityLabel("收录内容")
                .accessibilityIdentifier("wiki-quick-capture-field")
            if isSubmitting {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    /// 反馈只占一行：错误 > 连续收录结果 > 识别说明 > 用法说明；右侧收录按钮
    private var footer: some View {
        HStack(spacing: Design.Spacing.md) {
            Group {
                if let errorText {
                    Label(errorText, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Design.Palette.danger)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("wiki-quick-capture-error")
                } else if let lastCaptured, trimmed.isEmpty {
                    Label(lastCaptured, systemImage: "checkmark")
                        .foregroundStyle(.secondary)
                } else if !trimmed.isEmpty {
                    Text(interpretation)
                        .foregroundStyle(.secondary)
                        .truncationMode(.middle)
                } else {
                    Text("类型自动识别，收下后先进入待整理")
                        .foregroundStyle(.tertiary)
                }
            }
            .font(Design.Font.captureHint)
            // 恒为一行：面板尺寸呈现时量定后不再变（长错误截断，全文可选中 / 悬停看）
            .lineLimit(1)
            .help(errorText ?? "")
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("收录") { submit(continuous: false) }
                .modifier(CaptureSubmitButtonStyle())
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty || isSubmitting)
                .help("收录（↩）；⌥↩ 收录后继续输入下一条；Esc 收起")
                .accessibilityIdentifier("wiki-quick-capture-submit")
        }
        .padding(.leading, Design.Metrics.captureIconWidth + Design.Spacing.md)
    }

    private var continuousShortcut: some View {
        Button("连续收录") { submit(continuous: true) }
            .keyboardShortcut(.return, modifiers: .option)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private var resolvedURL: URL? {
        URLFixup.httpsURL(from: text)
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 实时显示输入会被怎样解释：链接（含裸域名补 https）还是按名称手录
    private var interpretation: String {
        guard let url = resolvedURL else { return "将按名称收录" }
        let display = url.absoluteString.replacingOccurrences(of: "https://", with: "")
        return "将收录链接 · \(display)"
    }

    private func submit(continuous: Bool) {
        let value = trimmed
        guard !value.isEmpty, !isSubmitting else { return }
        let resolvedURL = URLFixup.httpsURL(from: value)
        // 预填 URL 原样收下时带上热键读到的页面标题（编排层只补空缺）；
        // 用户改过输入就不再对应当初读到的那一页，标题作废
        let suggestedTitle = trimmed == quickCapture.seed && !quickCapture.suggestedTitle.isEmpty
            ? quickCapture.suggestedTitle
            : nil
        let payload = if let resolvedURL {
            CapturePayload(source: .url, value: resolvedURL.absoluteString, title: suggestedTitle)
        } else {
            CapturePayload(source: .name, value: value)
        }

        if continuous {
            // 连续模式留在面板里：就地一行反馈，等提交完继续输入
            isSubmitting = true
            errorText = nil
            Task {
                defer { isSubmitting = false }
                do {
                    switch try await captureService.submit(payload) {
                    case let .created(item, degraded):
                        lastCaptured = degraded
                            ? "已收下《\(item.title)》· 标题未抓到"
                            : "已收下《\(item.title)》"
                    case let .existing(item):
                        lastCaptured = "已在库：《\(item.title)》"
                    }
                    text = ""
                    focused = true
                } catch {
                    errorText = "收录失败：\(error.localizedDescription)"
                }
            }
        } else {
            // 2026-11-21 用户裁决：面板即收、默认成功，结果（成功/已在库/失败）
            // 由独立 toast 告知——收录不等网络，面板里不再 loading。
            // Task 挂在本视图上：面板 orderOut 后宿主视图仍被控制器持有，任务照跑
            dismiss()
            Task {
                do {
                    switch try await captureService.submit(payload) {
                    case let .created(item, degraded):
                        // 成功/失败字样要明示（2026-11-21 用户裁决）：图标只是辅助
                        toastCenter.show(ToastCenter.Message(
                            style: .success,
                            text: "收录成功：《\(item.title)》",
                            detail: degraded ? "标题未抓到" : nil
                        ))
                    case let .existing(item):
                        toastCenter.show(ToastCenter.Message(
                            style: .success,
                            text: "已在库：《\(item.title)》"
                        ))
                    }
                } catch {
                    toastCenter.show(ToastCenter.Message(
                        style: .failure,
                        text: "收录失败",
                        detail: error.localizedDescription
                    ))
                }
            }
        }
    }

    private func dismiss() {
        quickCapture.dismiss()
    }
}

// MARK: - 收录按钮：macOS 26 用系统玻璃强调样式（与面板同一种 Liquid Glass），更早系统用强调按钮

private struct CaptureSubmitButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}
