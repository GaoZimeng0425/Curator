import AppKit
import Foundation
import Observation

// MARK: - 快捷收录入口（热键/按钮共用）

//
// 所有收录入口（工具栏＋/⌘⇧C/热键）统一呈现快捷收录玻璃面板（QuickCapturePanelController 跟随 isPresented）：剪贴板是 http(s) 链接（含裸域名）
// 则预填 seed（可全选替换、可取消），不再按剪贴板静默直收——
// 单输入框：URL 或名称，↩ 收下，Esc 取消。类型识别全自动，无字段可填。

@Observable
@MainActor
final class QuickCaptureCenter {
    var isPresented = false
    /// 预填的初始文本（前台浏览器当前页 URL 或剪贴板 URL 或空）；浮层每次 begin 时覆盖。
    var seed = ""
    /// 预填 URL 随行的页面标题（热键从前台浏览器读到的）：输入框未被改动地收下时
    /// 作为条目标题参与收录（只补空缺）；每次 begin 时覆盖。
    var suggestedTitle = ""
    /// 面板已成为 key 窗口后由面板控制器递增：内容视图据此聚焦输入框。
    /// （内容在面板上屏前就已建好，onAppear 时设焦点会落空）
    private(set) var focusRequest = 0

    func requestFocus() {
        focusRequest += 1
    }

    func requestBegin(seed: String? = nil, title: String? = nil) {
        self.seed = seed ?? ClipboardReader.likelyURL() ?? ""
        suggestedTitle = title ?? ""
        isPresented = true
    }

    func dismiss() {
        isPresented = false
    }
}

nonisolated enum ClipboardReader {
    /// 剪贴板纯文本且是链接（含裸域名）→ 补全为绝对 http(s) URL 返回；否则 nil。
    static func likelyURL() -> String? {
        guard let text = NSPasteboard.general.string(forType: .string) else { return nil }
        return URLFixup.httpsURL(from: text)?.absoluteString
    }
}
