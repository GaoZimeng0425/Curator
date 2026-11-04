import Foundation

// MARK: - 轻量提示条（收录成功/已在库/失败）

/// 全局单条 capsule 提示：WikiSceneView 顶部 overlay；2.5s 自动消失。
@Observable
@MainActor
final class ToastCenter {
    private(set) var message: String?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String) {
        dismissTask?.cancel()
        self.message = message
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }
}
