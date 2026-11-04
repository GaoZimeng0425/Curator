import AppKit
import SwiftUI

// MARK: - 最小收录浮层（所有收录入口的统一落点，剪贴板 URL 自动预填）

//
// 单输入框：粘贴 URL 或直接命名（技术栈等）。↩ 收下，Esc 取消。
// 类型识别、元数据抓取、判重全部自动——没有可填的字段。

struct WikiQuickCaptureView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(WikiCaptureService.self) private var captureService
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var errorText: String?
    @State private var isSubmitting = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("收录")
                .font(.headline)
            TextField("粘贴 URL，或输入名称（如技术栈）", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(submit)
                .accessibilityIdentifier("wiki-quick-capture-field")
            if !trimmed.isEmpty {
                Text(interpretation)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            HStack {
                Text("↩ 收下 · Esc 取消")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if isSubmitting {
                    ProgressView().controlSize(.small)
                }
                Button("取消") { dismiss() }
                Button("收录", action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty || isSubmitting)
            }
            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .frame(width: 440)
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

    private func submit() {
        let value = trimmed
        guard !value.isEmpty, !isSubmitting else { return }
        isSubmitting = true
        errorText = nil
        Task {
            defer { isSubmitting = false }
            do {
                let resolvedURL = URLFixup.httpsURL(from: value)
                let payload: CapturePayload = if let resolvedURL {
                    CapturePayload(source: .url, value: resolvedURL.absoluteString)
                } else {
                    CapturePayload(source: .name, value: value)
                }
                switch try await captureService.submit(payload) {
                case let .created(item, degraded):
                    toast.show(degraded
                        ? "已收下《\(item.title)》，未获取到网页标题（可在详情就地改）"
                        : "已收下 → 待整理（\(library.inboxCount)）· 《\(item.title)》")
                case let .existing(item):
                    toast.show("已在库：《\(item.title)》")
                }
                dismiss()
            } catch {
                errorText = "收录失败：\(error.localizedDescription)"
            }
        }
    }
}
