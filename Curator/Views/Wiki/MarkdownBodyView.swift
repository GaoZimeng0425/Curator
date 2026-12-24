import AppKit
import SwiftUI
import WebKit

// MARK: - 正文渲染：GitHub 同款 HTML 交 WKWebView

//
// README 混写的原生 HTML（徽章/居中/表格/details/明暗 picture）原样呈现（转换见 MarkdownHTML）。
// WebView 高度随内容撑开（量高脚本回报），滚动交给外层详情 ScrollView；
// 正文里点出的链接一律交系统浏览器，相对链接按条目原链接补全。
//
// 性能（2026-11-14 实测）：详情按条目 `.id` 重建，旧实现每次点选都新建 WKWebView——
// 新 web 进程启动时 WebKit 要重新登记全部用户字体（registerUserInstalledFonts），单次 30–90ms。
// 现在 WKWebView 走复用池：拆下的实例回池，下次点选直接换内容，不再起新进程。

struct MarkdownBodyView: View {
    let markdown: String
    /// 条目原链接：README 里的相对路径（docs/x.png、README.zh-CN.md）按它解析
    var sourceURL: String?
    /// Wiki 页里的条目链接（curator-item://<id>）点了交给它；nil = 条目正文，这类链接一律不响应
    var onOpenItem: ((String) -> Void)?
    /// Wiki 页里的互链（curator-wiki://page/<slug>）点了交给它
    var onOpenWikiPage: ((String) -> Void)?

    @Environment(\.linkOpener) private var linkOpener
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        MarkdownWebView(
            markdown: markdown,
            baseURL: MarkdownHTML.baseURL(for: sourceURL),
            onHeightChange: { contentHeight = $0 },
            onOpenLink: { url in
                if url.scheme == MarkdownHTML.itemLinkScheme {
                    // 只有 Wiki 页渲染出来的条目链接才有处理者；条目正文里冒充的同名链接不响应
                    if let id = url.host {
                        onOpenItem?(id)
                    }
                } else if url.scheme == MarkdownHTML.wikiLinkScheme {
                    if let slug = MarkdownHTML.wikiPageSlug(from: url) {
                        onOpenWikiPage?(slug)
                    }
                } else {
                    linkOpener.open(url)
                }
            }
        )
        // 首帧给 1pt：WebKit 先按列宽排版，量出真实高度再撑开，不出现空白占位
        .frame(height: max(contentHeight, 1))
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("wiki-detail-body")
    }
}

// MARK: - WKWebView 桥

private struct MarkdownWebView: NSViewRepresentable {
    let markdown: String
    let baseURL: URL?
    let onHeightChange: (CGFloat) -> Void
    let onOpenLink: (URL) -> Void

    func makeCoordinator() -> MarkdownWebCoordinator {
        MarkdownWebCoordinator()
    }

    func makeNSView(context: Context) -> MarkdownBodyWebView {
        MarkdownWebViewPool.shared.dequeue(coordinator: context.coordinator)
    }

    func updateNSView(_ webView: MarkdownBodyWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onHeightChange = onHeightChange
        coordinator.onOpenLink = onOpenLink
        coordinator.load(markdown: markdown, baseURL: baseURL, into: webView)
    }

    static func dismantleNSView(_ webView: MarkdownBodyWebView, coordinator _: MarkdownWebCoordinator) {
        MarkdownWebViewPool.shared.recycle(webView)
    }
}

/// 委托面：按内容去重加载、量高回报、导航裁决（裁决口径见 MarkdownHTML.navigationDecision）。
final class MarkdownWebCoordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    var onHeightChange: (CGFloat) -> Void = { _ in }
    var onOpenLink: (URL) -> Void = { _ in }

    private var loadedMarkdown: String?
    private var baseURL: URL?
    /// 自己发起的首载尚未放行：此时的主框架导航就是 loadHTMLString 本身
    private var awaitingDocumentLoad = false

    func load(markdown: String, baseURL: URL?, into webView: WKWebView) {
        guard markdown != loadedMarkdown || baseURL != self.baseURL else { return }
        loadedMarkdown = markdown
        self.baseURL = baseURL
        awaitingDocumentLoad = true
        let fragment = MarkdownHTML.fragment(from: markdown, base: baseURL)
        webView.loadHTMLString(MarkdownHTML.document(body: fragment), baseURL: baseURL)
    }

    func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == MarkdownHTML.heightMessageName, let height = message.body as? NSNumber else { return }
        onHeightChange(CGFloat(truncating: height))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        let decision = MarkdownHTML.navigationDecision(
            url: navigationAction.request.url,
            isLinkActivation: navigationAction.navigationType == .linkActivated,
            isPendingDocumentLoad: awaitingDocumentLoad && navigationAction.targetFrame?.isMainFrame == true,
            documentURL: webView.url,
            base: baseURL
        )
        switch decision {
        case .allow:
            awaitingDocumentLoad = false
            return .allow
        case .cancel:
            return .cancel
        case let .openExternally(url):
            onOpenLink(url)
            return .cancel
        }
    }
}

// MARK: - 复用池（同一时刻最多两只：切换条目时新旧交替，其余回收）

final class MarkdownWebViewPool {
    static let shared = MarkdownWebViewPool()
    /// 测试可建独立池；应用内一律用 shared
    private var idle: [MarkdownBodyWebView] = []
    private let maxIdle = 2

    func dequeue(coordinator: MarkdownWebCoordinator) -> MarkdownBodyWebView {
        let webView = idle.popLast() ?? MarkdownBodyWebView.make()
        webView.attach(coordinator)
        return webView
    }

    /// 启动后预热一只：先起好 web 进程（空文档），首次点选不再承担进程启动与字体登记
    func prewarm() {
        guard idle.isEmpty else { return }
        let webView = MarkdownBodyWebView.make()
        webView.loadHTMLString("<html></html>", baseURL: nil)
        idle.append(webView)
    }

    func recycle(_ webView: MarkdownBodyWebView) {
        webView.detach()
        guard idle.count < maxIdle, !idle.contains(where: { $0 === webView }) else { return }
        idle.append(webView)
    }
}

/// 量高消息中转：WKUserContentController 强持有 handler，且同名只能注册一次；
/// 实例随 WebView 终身注册，复用时只换 weak target，避免反复增删 handler。
private final class HeightMessageRelay: NSObject, WKScriptMessageHandler {
    weak var target: MarkdownWebCoordinator?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// 正文 WebView：高度 = 内容高度、自身不滚动，滚轮整体交还外层详情页；
/// 右键菜单去掉在这里打不开或无意义的项（新窗口/下载/重新载入）。
final class MarkdownBodyWebView: WKWebView {
    private let relay = HeightMessageRelay()

    /// 接上本次显示的协调器：导航裁决与量高回报都转给它
    func attach(_ coordinator: MarkdownWebCoordinator) {
        navigationDelegate = coordinator
        relay.target = coordinator
    }

    /// 回池前断开：停掉未完成的加载，旧协调器不再收到任何回调
    func detach() {
        stopLoading()
        navigationDelegate = nil
        relay.target = nil
    }

    static func make() -> MarkdownBodyWebView {
        let configuration = WKWebViewConfiguration()
        // 内容 JS 关闭：README 里的脚本一行不跑；量高脚本属应用注入（WKUserScript），照常运行
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let controller = configuration.userContentController
        controller.addUserScript(WKUserScript(
            source: MarkdownHTML.heightReportingScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: .defaultClient
        ))
        let webView = MarkdownBodyWebView(frame: .zero, configuration: configuration)
        controller.add(webView.relay, contentWorld: .defaultClient, name: MarkdownHTML.heightMessageName)
        // 原生质感：透明底跟随详情列动态底色；明暗交 CSS prefers-color-scheme 双外观，
        // <picture> 的明暗源与窗口外观同步选择
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = .clear
        return webView
    }

    override func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        var previousKept: NSMenuItem?
        for item in menu.items {
            let hidden = Self.hiddenMenuItems.contains(item.identifier?.rawValue ?? "")
            // 删项后不留首部或连续的分隔线
            let redundantSeparator = item.isSeparatorItem && (previousKept?.isSeparatorItem ?? true)
            if hidden || redundantSeparator {
                menu.removeItem(item)
            } else {
                previousKept = item
            }
        }
        if let last = menu.items.last, last.isSeparatorItem {
            menu.removeItem(last)
        }
        super.willOpenMenu(menu, with: event)
    }

    private static let hiddenMenuItems: Set<String> = [
        "WKMenuItemIdentifierReload",
        "WKMenuItemIdentifierGoBack",
        "WKMenuItemIdentifierGoForward",
        "WKMenuItemIdentifierOpenLink",
        "WKMenuItemIdentifierOpenLinkInNewWindow",
        "WKMenuItemIdentifierDownloadLinkedFile",
        "WKMenuItemIdentifierOpenImageInNewWindow",
        "WKMenuItemIdentifierDownloadImage",
        "WKMenuItemIdentifierOpenFrameInNewWindow",
        "WKMenuItemIdentifierOpenMediaInNewWindow",
        "WKMenuItemIdentifierDownloadMedia",
    ]
}
