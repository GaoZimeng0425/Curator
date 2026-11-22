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

// MARK: - 进度模型（WebView 的 estimatedProgress → SwiftUI 的桥）

@MainActor
final class OriginalPageModel: ObservableObject {
    /// 0..<1；1 与 0 都不画线（未开始/已完成）
    @Published var progress: Double = 0
}

/// SwiftUI 容器：WebView + 顶部 2pt 琥珀进度线（完成后随条件渲染消失）。
struct OriginalPagePane: View {
    let url: URL
    /// 被拦的跨域链接交系统浏览器（经 LinkOpener 注入，测试可桩）
    let onOpenExternal: (URL) -> Void

    @StateObject private var model = OriginalPageModel()

    var body: some View {
        OriginalPageWebView(url: url, model: model, onOpenExternal: onOpenExternal)
            .overlay(alignment: .top) { progressLine }
            .accessibilityIdentifier("wiki-detail-original-page")
    }

    @ViewBuilder
    private var progressLine: some View {
        if model.progress > 0, model.progress < 1 {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Design.Palette.accent)
                    .frame(width: max(4, geo.size.width * model.progress), height: 2)
            }
            .frame(height: 2)
            .animation(Design.Motion.hover, value: model.progress)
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

/// 委托面：导航裁决 + 进度观察。零页面内容读取（只消费导航状态信号）。
@MainActor
final class OriginalPageCoordinator: NSObject, WKNavigationDelegate {
    var onOpenExternal: (URL) -> Void
    private let baseHost: String?
    private weak var model: OriginalPageModel?
    private var observation: NSKeyValueObservation?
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
        observation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
            MainActor.assumeIsolated {
                self?.model?.progress = change.newValue ?? 0
            }
        }
        webView.load(URLRequest(url: url))
    }

    /// 停观察（dismantle 与失败路径共用）
    func shutDown() {
        observation?.invalidate()
        observation = nil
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
}
