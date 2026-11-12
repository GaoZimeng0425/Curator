import Foundation
import SwiftUI

// MARK: - 轻量提示条（收录成功/信息/失败）

// 全局单条提示：WikiSceneView 右下角 overlay；2.5s 自动消失。
// 只携带一条消息与语义类型，颜色/图标由视图层从 Design 取，不在这里堆样式。

nonisolated enum ToastKind: Sendable {
    case success
    case info
    case error

    var symbolName: String {
        switch self {
        case .success: "checkmark"
        case .info: "info.circle"
        case .error: "exclamationmark"
        }
    }
}

@Observable
@MainActor
final class ToastCenter {
    private(set) var message: String?
    private(set) var kind: ToastKind = .success
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, kind: ToastKind = .success) {
        dismissTask?.cancel()
        self.message = message
        self.kind = kind
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        message = nil
    }
}

// MARK: - 提示条视图

// 实起底 + 发丝描边 + 琥珀语义图标；右下角出现，绝不遮挡列表顶部的搜索框。

struct ToastView: View {
    let message: String
    let kind: ToastKind

    var body: some View {
        HStack(alignment: .top, spacing: Design.Spacing.sm) {
            Image(systemName: kind.symbolName)
                .font(.system(size: Design.Metrics.toastIconSize, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: Design.Spacing.lg, alignment: .center)

            Text(message)
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Design.Metrics.toastPaddingH)
        .padding(.vertical, Design.Metrics.toastPaddingV)
        .frame(maxWidth: Design.Metrics.toastMaxWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.toast, style: .continuous)
                .fill(Design.Palette.raised)
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.toast, style: .continuous)
                        .stroke(Design.Palette.hairlineStrong, lineWidth: Design.Metrics.toastBorderWidth)
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .accessibilityIdentifier("wiki-toast")
    }

    private var tint: SwiftUI.Color {
        switch kind {
        case .success, .info: Design.Palette.accent
        case .error: Design.Palette.danger
        }
    }
}
