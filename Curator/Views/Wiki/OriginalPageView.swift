import AppKit
import SwiftUI
import WebKit

// MARK: - 原文查看器（详情页「正文 | 原文」切换的原文面，2026-11-20）

//
// 隔离的独立实例（对齐 BilibiliPlayerView 的隔离模式，第三个 WebView 家族）：
// JS 开（原页必需）、nonPersistent（零 cookie/存储——无登录态，微信文章即读
// 即走）、绝不进正文池（MarkdownWebViewPool 的实例 JS 关、菜单/滚轮被覆写）。
// 页面自持滚动（不转发滚轮给外层——这是全页浏览，不是文档片段）。
// 导航裁决 = OriginalPageLogic 纯函数：首载放行；同域续行；跨域点击交系统
// 浏览器；跨域重定向放行（短链解析的现实链路）。App 零注入零 DOM 读取。

/// 导航裁决（纯函数，OriginalPageTests 直钉）：同域 = 与 baseHost 裸域或子域等价。
nonisolated enum OriginalPageLogic {
    static func allowsMainFrameNavigation(
        isFirstLoad: Bool,
        isLinkActivation: Bool,
        host: String?,
        baseHost: String?
    ) -> Bool {
        if isFirstLoad {
            return true
        }
        // 跨域用户手势（link-activation）→ 拦下交系统浏览器（调用方 cancel +
        // onOpenExternal）；跨域非点击（http→https / 短链解析等重定向链）→ 放行，
        // 否则正常站点的跳转链都会被拦断
        guard isSameHost(host, baseHost) else { return !isLinkActivation }
        return true
    }

    /// 裸域或任意子域等价（大小写不敏感）。
    static func isSameHost(_ a: String?, _ b: String?) -> Bool {
        guard let a = a?.lowercased(), let b = b?.lowercased(), !a.isEmpty, !b.isEmpty else {
            return false
        }
        return a == b || a.hasSuffix(".\(b)") || b.hasSuffix(".\(a)")
    }
}

// MARK: - 加载状态（导航信号 → SwiftUI 的桥）

/// 原文页走到哪一步（纯状态，OriginalPageTests 直钉）
nonisolated enum OriginalPagePhase: Equatable {
    /// 还没有任何内容：骨架
    case waiting
    /// 页面已经出来，剩下的还在加载：角上转圈
    case arriving
    case ready
    /// 一点内容都没拿到
    case failed

    private var hasPage: Bool {
        self == .arriving || self == .ready
    }

    /// 又开始一次加载：页面已经在的（站内点链接）照旧看着，不退回骨架
    var afterStart: OriginalPagePhase {
        hasPage ? .arriving : .waiting
    }

    /// 没加载成：页面已经在的留着
    var afterFailure: OriginalPagePhase {
        hasPage ? .ready : .failed
    }
}

@MainActor
final class OriginalPageModel: ObservableObject {
    @Published var phase: OriginalPagePhase = .waiting
}

/// SwiftUI 容器：WebView + 加载状态。2026-12-26 起不再画顶部进度线——loading 只有转圈和骨架屏两种（用户）。
struct OriginalPagePane: View {
    let url: URL
    /// 被拦的跨域链接交系统浏览器（经 LinkOpener 注入，测试可桩）
    let onOpenExternal: (URL) -> Void

    @StateObject private var model = OriginalPageModel()

    var body: some View {
        Group {
            if model.phase == .failed {
                failure
            } else {
                OriginalPageWebView(url: url, model: model, onOpenExternal: onOpenExternal)
                    .opacity(model.phase == .waiting ? 0 : 1)
                    .overlay(alignment: .top) {
                        if model.phase == .waiting {
                            ArticleSkeletonView(label: "正在打开原文", accessibilityID: "wiki-original-loading")
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if model.phase == .arriving {
                            arrivingSpinner
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("wiki-detail-original-page")
    }

    private var arrivingSpinner: some View {
        ProgressView()
            .controlSize(.small)
            .padding(Design.Spacing.sm)
            .background(.regularMaterial, in: Circle())
            .padding(Design.Spacing.sm)
            .allowsHitTesting(false)
            .accessibilityLabel("原文还在加载")
    }

    private var failure: some View {
        EmptyStateView(
            symbol: "exclamationmark.triangle",
            title: "原文没打开",
            reason: "可能是没有网络，或者网站没有回应。"
        ) {
            HStack(spacing: Design.Spacing.sm) {
                Design.GlassButton("在浏览器打开") { onOpenExternal(url) }
                Design.GlassButton("再试一次", prominent: true) { model.phase = .waiting }
                    .accessibilityIdentifier("wiki-original-retry")
            }
        }
    }
}

// MARK: - NSViewRepresentable（隔离 WKWebView）

struct OriginalPageWebView: NSViewRepresentable {
    /// 原文地址（条目 url；条目切换由父视图按 item.id 整树重建，不在此重载）
    let url: URL
    /// 域基（条目 url 的 host）：同域续行判定的比对基
    let baseHost: String?
    let model: OriginalPageModel
    let onOpenExternal: (URL) -> Void

    init(url: URL, model: OriginalPageModel, onOpenExternal: @escaping (URL) -> Void) {
        self.url = url
        baseHost = url.host
        self.model = model
        self.onOpenExternal = onOpenExternal
    }

    func makeCoordinator() -> OriginalPageCoordinator {
        OriginalPageCoordinator(baseHost: baseHost, model: model, onOpenExternal: onOpenExternal)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        context.coordinator.start(url: url, webView: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // 闭包随环境更新到最新（协调器长于单次视图求值）；url 变化=条目切换，
        // 父视图按 item.id 整树重建（不在此重载）
        context.coordinator.onOpenExternal = onOpenExternal
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: OriginalPageCoordinator) {
        // 切条目 / 切回正文 / Esc 收浮层 → 视图出树 → 销毁停载：不留后台加载与音频
        coordinator.shutDown()
        webView.stopLoading()
    }
}

/// 委托面：导航裁决 + 加载状态。零页面内容读取（只消费导航状态信号）。
@MainActor
final class OriginalPageCoordinator: NSObject, WKNavigationDelegate {
    var onOpenExternal: (URL) -> Void
    private let baseHost: String?
    private weak var model: OriginalPageModel?
    /// 首载（本视图自己发起的 load）尚未被裁决消费
    private var firstLoadPending = true

    init(
        baseHost: String?,
        model: OriginalPageModel,
        onOpenExternal: @escaping (URL) -> Void
    ) {
        self.baseHost = baseHost
        self.model = model
        self.onOpenExternal = onOpenExternal
        super.init()
    }

    func start(url: URL, webView: WKWebView) {
        // load(URLRequest) 而非裸 URL：macOS 27 SDK 新增的 load(URL) 重载仅 27+ 可用，
        // 显式包 URLRequest 保持 15.0 部署目标（与 BilibiliPlayerView 同口径）
        webView.load(URLRequest(url: url))
    }

    /// 视图已经拆掉：停载引起的「取消」不再改状态，免得盖掉重试那一次的
    func shutDown() {
        model = nil
    }

    // MARK: WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard navigationAction.targetFrame?.isMainFrame == true else {
            // 子框架属页面自身内容（不可信第三方，不注入不读取），不进裁决口径
            return .allow
        }
        let isFirstLoad = firstLoadPending
        firstLoadPending = false
        let allowed = OriginalPageLogic.allowsMainFrameNavigation(
            isFirstLoad: isFirstLoad,
            isLinkActivation: navigationAction.navigationType == .linkActivated,
            host: navigationAction.request.url?.host,
            baseHost: baseHost
        )
        guard !allowed else { return .allow }
        if let url = navigationAction.request.url {
            onOpenExternal(url)
        }
        return .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        move { $0.afterStart }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        move { _ in .arriving }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        move { _ in .ready }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        move { $0.afterFailure }
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        move { $0.afterFailure }
    }

    /// 网页进程没了，页面只剩空白
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        move { _ in .failed }
    }

    private func move(_ next: (OriginalPagePhase) -> OriginalPagePhase) {
        guard let model else { return }
        let phase = next(model.phase)
        if phase != model.phase {
            model.phase = phase
        }
    }
}
