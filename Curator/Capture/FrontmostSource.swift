import AppKit
import ApplicationServices
import Foundation

// MARK: - 前台浏览器读取（热键预填用：AX 主路 + AppleScript 兜底）

// 读的是前台浏览器「当前标签页」的 URL 与标题，不碰页面内容、不碰选中文字、
// 不碰剪贴板——正文由 App 侧 ArticleExtractor 自己发请求提取。
// 主路 Accessibility API：对 Chromium 系必须先设 AXManualAccessibility（平时不构建
// 无障碍树，不设这个开关 AX 查询全空）；兜底 AppleScript 仅覆盖 Safari 与
// Chromium 可脚本家系（Firefox 不响应此类 AppleScript，只能靠主路）。
// 参考实现：qiaomu-jot（MIT，github.com/joeseesun/qiaomu-jot）的 SourceContext。

/// 前台浏览器快照：热键触发瞬间在自家面板上屏之前采集（面板是非激活浮层，
/// 上屏后浏览器仍是 frontmost，但约定仍是「先读后显」，不赌顺序）。
struct FrontmostPage: Equatable {
    var appName: String
    var bundleID: String
    var url: URL?
    var pageTitle: String?
}

enum FrontmostSource {
    /// 读取前台浏览器当前页。nil = 前台不是浏览器（或不是本应用之外的任何东西）。
    /// 必须在任何自家 UI 拿走焦点之前调用。
    static func read() -> FrontmostPage? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier,
              FrontmostLogic.isBrowser(id)
        else { return nil }
        var page = FrontmostPage(appName: app.localizedName ?? id, bundleID: id, url: nil, pageTitle: nil)
        let pid = app.processIdentifier

        // 无辅助功能权限时只剩 AppleScript 兜底可用（会触发自动化授权）
        if AXIsProcessTrusted() {
            AXBrowser.enableWebAccessibility(pid: pid)
            let window = AXBrowser.focusedWindow(pid: pid)
            let area = AXBrowser.focusedElement().flatMap(AXBrowser.webArea(containing:))
                ?? window.flatMap(AXBrowser.findWebArea(in:))
            page.url = area.flatMap(AXBrowser.url)
            page.pageTitle = area.flatMap { AXBrowser.string($0, kAXTitleAttribute) }.flatMap(nonEmpty)
                // 窗口标题常带「 - Google Chrome」后缀：AXWebArea 没给标题时才用，先清洗
                ?? window.flatMap { AXBrowser.string($0, kAXTitleAttribute) }
                .map { FrontmostLogic.cleanBrowserTitle($0, appName: page.appName) }
        }
        if page.url == nil {
            fillFromAppleScript(&page)
        }
        return page
    }

    private static func nonEmpty(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// AppleScript 兜底（Safari front document / Chromium 系 active tab）：
    /// 首次对某浏览器执行会弹一次「自动化」授权；拒绝或失败则维持 nil。
    private static func fillFromAppleScript(_ page: inout FrontmostPage) {
        guard let script = FrontmostLogic.appleScriptSource(for: page.bundleID) else { return }
        var err: NSDictionary?
        guard let list = NSAppleScript(source: script)?.executeAndReturnError(&err),
              list.numberOfItems >= 2
        else { return }
        page.url = list.atIndex(1)?.stringValue.flatMap(URL.init(string:))
        if let t = list.atIndex(2)?.stringValue {
            page.pageTitle = nonEmpty(t)
        }
    }
}

// MARK: - 纯逻辑（单测面：分类 / 标题清洗 / AppleScript 源串）

nonisolated enum FrontmostLogic {
    /// 浏览器 bundleID 名单（qiaomu-jot 同源的常用家系）。
    private static let browsers: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome", "com.google.Chrome.canary",
        "company.thebrowser.Browser", "company.thebrowser.dia", "com.microsoft.edgemac", "com.brave.Browser",
        "org.mozilla.firefox", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "app.zen-browser.zen",
        "com.kagi.kagimacOS", "ai.perplexity.comet", "com.openai.atlas", "org.chromium.Chromium",
    ]

    /// 响应 `active tab of front window` 的 Chromium 可脚本家系（Firefox 不在其中；
    /// Dia 2026-11-21 本机实测响应同款接口，已收录——qiaomu 名单里没有它）。
    private static let chromiumScriptable: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary", "company.thebrowser.Browser", "company.thebrowser.dia",
        "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi", "org.chromium.Chromium",
    ]

    static func isBrowser(_ bundleID: String) -> Bool {
        bundleID.hasPrefix("com.apple.Safari") || browsers.contains(bundleID)
    }

    /// AppleScript 兜底源串；nil = 该浏览器不可脚本化（Firefox 等，只能靠 AX 主路）。
    static func appleScriptSource(for bundleID: String) -> String? {
        if bundleID.hasPrefix("com.apple.Safari") {
            "tell application id \"\(bundleID)\" to return {URL, name} of front document"
        } else if chromiumScriptable.contains(bundleID) {
            "tell application id \"\(bundleID)\" to return {URL, title} of active tab of front window"
        } else {
            nil
        }
    }

    /// 窗口标题去掉浏览器自身后缀（「标题 - Google Chrome」「标题 — Arc」）。
    static func cleanBrowserTitle(_ title: String, appName: String) -> String {
        var t = title
        for sep in [" - ", " — ", " – "] where t.hasSuffix(sep + appName) {
            t = String(t.dropLast((sep + appName).count))
        }
        if let r = t.range(of: #" [-—–] (Google Chrome|Microsoft Edge|Mozilla Firefox|Brave|Vivaldi|Opera)( [-—–] .*)?$"#,
                           options: .regularExpression)
        {
            t.removeSubrange(r)
        }
        return t.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - AX 薄封装（浏览器读取所需的最小面）

enum AXBrowser {
    private static func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }

    static func string(_ el: AXUIElement, _ name: String) -> String? {
        attr(el, name) as? String
    }

    private static func element(_ v: CFTypeRef?) -> AXUIElement? {
        guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        // CFTypeID 已核对；AXUIElement 是 CF 类型，unsafeBitCast 是无 force_cast 的标准转法
        return unsafeBitCast(v, to: AXUIElement.self)
    }

    /// kAXURLAttribute 的返回两态：CFURL 或字符串（浏览器两种都见过）。
    static func url(_ el: AXUIElement) -> URL? {
        if let u = attr(el, kAXURLAttribute) as? URL {
            return u
        }
        return (attr(el, kAXURLAttribute) as? String).flatMap(URL.init(string:))
    }

    static func focusedElement() -> AXUIElement? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, timeoutSeconds)
        return element(attr(sys, kAXFocusedUIElementAttribute))
    }

    static func focusedWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeoutSeconds)
        return element(attr(app, kAXFocusedWindowAttribute))
    }

    /// Chromium 平时不构建无障碍树，必须手动打开这个开关，否则 AX 查询全空。
    /// 对 Safari 等非 Chromium 设置只是无害的属性不存在错误。
    static func enableWebAccessibility(pid: pid_t) {
        AXUIElementSetAttributeValue(
            AXUIElementCreateApplication(pid),
            "AXManualAccessibility" as CFString,
            kCFBooleanTrue
        )
    }

    /// 从焦点元素向上爬 parent 找 AXWebArea（上限 60 层防异常深树）。
    static func webArea(containing el: AXUIElement) -> AXUIElement? {
        var cur: AXUIElement? = el
        for _ in 0 ..< 60 {
            guard let c = cur else { return nil }
            if string(c, kAXRoleAttribute) == "AXWebArea" {
                return c
            }
            cur = element(attr(c, kAXParentAttribute))
        }
        return nil
    }

    /// 兜底 BFS：窗口子树里找第一个 AXWebArea（上限 600 节点防大页面卡读）。
    static func findWebArea(in root: AXUIElement) -> AXUIElement? {
        var queue = [root]
        var visited = 0
        while !queue.isEmpty, visited < 600 {
            let el = queue.removeFirst()
            visited += 1
            if string(el, kAXRoleAttribute) == "AXWebArea" {
                return el
            }
            if let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: kids)
            }
        }
        return nil
    }

    /// 单次 AX 消息预算（秒）：读取发生在热键触发瞬间，慢应用不值得等。
    private static let timeoutSeconds: Float = 0.4
}
