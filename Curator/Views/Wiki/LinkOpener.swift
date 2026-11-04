import AppKit
import SwiftUI

// MARK: - 系统接缝：打开/拷贝链接

//
// NSWorkspace.open 与剪贴板写入都是 AppKit 副作用，经此协议位注入——
// 详情/右键/↩ 共用一个实现，测试注入桩即可断言「真的被调用」。

protocol LinkOpening: AnyObject {
    /// 打开外部链接；返回是否成功。
    @discardableResult func open(_ url: URL) -> Bool
    /// 拷贝字符串到系统剪贴板。
    func copy(_ text: String)
}

final class WorkspaceLinkOpener: LinkOpening {
    func open(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension EnvironmentValues {
    @Entry var linkOpener: any LinkOpening = WorkspaceLinkOpener()
}
