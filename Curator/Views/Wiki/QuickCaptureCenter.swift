import AppKit
import Foundation
import Observation

// MARK: - 快捷收录入口（热键/按钮共用）

//
// 所有收录入口（工具栏＋/⌘⇧C/热键）统一呈现最小浮层：剪贴板是 http(s) 链接（含裸域名）
// 则预填 seed（可全选替换、可取消），不再按剪贴板静默直收——
// 单输入框：URL 或名称，↩ 收下，Esc 取消。类型识别全自动，无字段可填。

@Observable
@MainActor
final class QuickCaptureCenter {
    var isPresented = false
    /// 预填的初始文本（剪贴板 URL 或空）；浮层每次 begin 时覆盖。
    var seed = ""

    func requestBegin(seed: String? = nil) {
        self.seed = seed ?? ClipboardReader.likelyURL() ?? ""
        isPresented = true
    }
}

nonisolated enum ClipboardReader {
    /// 剪贴板纯文本且是链接（含裸域名）→ 补全为绝对 http(s) URL 返回；否则 nil。
    static func likelyURL() -> String? {
        guard let text = NSPasteboard.general.string(forType: .string) else { return nil }
        return URLFixup.httpsURL(from: text)?.absoluteString
    }
}
