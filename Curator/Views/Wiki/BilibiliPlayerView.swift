import AppKit
import SwiftUI
import WebKit

// MARK: - B 站内嵌播放器（WKWebView 封装；US4.1/W1 播放态、ADR-002/T8）

//
// 隔离的独立实例（NFR-S1 四项配置）：JS 开（播放器必需）、nonPersistent（零 cookie/存储
// 持久化）、不复用关 JS 的正文池（MarkdownWebViewPool）、首载仅 player.bilibili.com
// （https，ATS）。同一时刻至多一个播放器（NFR-P1）：生命周期由 VideoPlaybackArea 门控——
// 点击前零 WebView（懒加载），切条目/Esc 经 dismantle 销毁停播。
// 导航裁决 = VideoPlaybackLogic.allowsMainFrameNavigation 纯函数（PR4.2）；App 零注入
// 零 DOM 读取（NFR-S4），导航结果只经 NavigationOutcome 状态枚举上抛。

struct BilibiliPlayerView: NSViewRepresentable {
    /// BV 形态 bvid（点击时由 videoSupport 现场解析传入；条目切换由父视图重建，bvid 不变即不变）
    let bvid: String
    /// 导航结果上抛（供 shouldBecomeUnavailable 判定，PR4.4）
    let onOutcome: (VideoPlaybackLogic.NavigationOutcome) -> Void
    /// 站外 link-activation 交系统浏览器（NFR-S2）——经 LinkOpener 注入，测试可桩
    let onOpenExternal: (URL) -> Void

    func makeCoordinator() -> BilibiliPlayerCoordinator {
        BilibiliPlayerCoordinator(onOutcome: onOutcome, onOpenExternal: onOpenExternal)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // NFR-S1 配置四项：JS 开（B 站播放器必需）· nonPersistent store（零凭据零持久化，
        // NFR-S3 自动成立）· 独立实例（不走 MarkdownWebViewPool——正文池内容 JS 关）·
        // 首载仅 player.bilibili.com（见 coordinator.start，https 走 ATS）
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        context.coordinator.start(bvid: bvid, webView: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // 父视图重建时回调闭包随环境更新到最新（协调器长于单次视图求值）；
        // bvid 变化=条目切换，父视图按 item.id 整树重建（不在此重载）
        context.coordinator.onOutcome = onOutcome
        context.coordinator.onOpenExternal = onOpenExternal
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: BilibiliPlayerCoordinator) {
        // PR4.3/NFR-P1：切条目/Esc（浮层收起）→ 视图出树 → 此处销毁停播：
        // 进行中的加载与已起的音频一并停住，不残留
        coordinator.shutDown()
        webView.stopLoading()
    }
}

/// 委托面：导航裁决 + 超时计时 + 结果上抛。零页面内容读取（NFR-S4：只消费状态信号）。
///
/// 显式 @MainActor（对抗评审 P2 修复，2026-11-19）：closed/timeoutTask/onOutcome 闭包
/// （父视图经它写 @State）必须全部落在主 actor——模块虽有 default-isolation=MainActor
/// 兜底，显式标注把「超时路径不脱离主 actor」钉成代码事实：startTimeout 里形成的
/// 非分离 Task 继承本 actor 隔离，Task.sleep 挂起不占主线程、恢复后 timedOut()
/// 仍在主 actor 执行（WKWebView API 与 @State 写入的线程契约由此成立）。
@MainActor
final class BilibiliPlayerCoordinator: NSObject, WKNavigationDelegate {
    var onOutcome: (VideoPlaybackLogic.NavigationOutcome) -> Void
    var onOpenExternal: (URL) -> Void

    private weak var webView: WKWebView?
    /// 首载（本视图自己发起的 player.html load）尚未被裁决消费
    private var firstLoadPending = true
    /// 超时计时（Task.sleep 取消型）：didCommit / 视图移除时取消（W1）
    private var timeoutTask: Task<Void, Never>?
    /// 结果通道已闭合（首次失败已上抛或已卸载）：迟到的 didFail 不再重复发射
    private var closed = false

    init(
        onOutcome: @escaping (VideoPlaybackLogic.NavigationOutcome) -> Void,
        onOpenExternal: @escaping (URL) -> Void
    ) {
        self.onOutcome = onOutcome
        self.onOpenExternal = onOpenExternal
    }

    /// 首载：player.bilibili.com（参数集与顺序由契约 C2 钉死、u1 测试覆盖；autoplay=1
    /// 由 URL 参数承载——App 不注入 JS）。首载主框架导航经 isFirstLoad 放行（PR4.2）。
    func start(bvid: String, webView: WKWebView) {
        self.webView = webView
        // load(URLRequest) 而非裸 URL：macOS 27 SDK 新增的 load(URL) 重载仅 27+ 可用，
        // 显式包 URLRequest 保持 15.0 部署目标（仓库既有 WebView 用法同口径）
        webView.load(URLRequest(url: BilibiliVideoLink.playerURL(bvid: bvid)))
        startTimeout()
    }

    /// 关闭结果通道并停计时（dismantle 与失败路径共用）
    func shutDown() {
        timeoutTask?.cancel()
        timeoutTask = nil
        closed = true
    }

    // MARK: WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard navigationAction.targetFrame?.isMainFrame == true else {
            // 子框属播放器页内部内容（NFR-S4：按不可信第三方呈现，不注入不读取），
            // 不在主框架裁决口径内（PR4.2 钉的是主框架）
            return .allow
        }
        let isFirstLoad = firstLoadPending
        firstLoadPending = false
        let isLinkActivation = navigationAction.navigationType == .linkActivated
        let allowed = VideoPlaybackLogic.allowsMainFrameNavigation(
            isFirstLoad: isFirstLoad,
            isLinkActivation: isLinkActivation,
            host: navigationAction.request.url?.host
        )
        guard !allowed else { return .allow }
        // 站外 link-activation：交系统浏览器（NFR-S2 一律 cancel + 浏览器）；
        // 站外非 link-activation（服务端重定向等）无用户手势语义——只拦死，不弹浏览器
        if isLinkActivation, let url = navigationAction.request.url {
            onOpenExternal(url)
        }
        return .cancel
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // 文档开始装载即视为起播路径健康：取消超时计时（W1；NFR-P3：仅 playing 态存在计时器）
        timeoutTask?.cancel()
        timeoutTask = nil
        // 播放器页面到了：封面上的转圈可以收了。通道不闭合，之后真的断了照样上报
        if !closed {
            onOutcome(.normal)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        reportFailure()
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        reportFailure()
    }

    // MARK: 私有

    private func startTimeout() {
        timeoutTask?.cancel()
        // 本方法在 @MainActor 类内——非分离 Task 的操作闭包继承主 actor 隔离：
        // sleep 恢复后 timedOut()（含 stopLoading 与 onOutcome 写 @State）仍在主 actor
        timeoutTask = Task { [weak self] in
            // 取消型计时：didCommit / shutDown 取消后不再触发（Task.sleep 抛取消即返回）
            try? await Task.sleep(for: .seconds(VideoPlaybackLogic.commitTimeout))
            guard !Task.isCancelled else { return }
            self?.timedOut()
        }
    }

    private func timedOut() {
        guard let webView else { return }
        // 评审 New-2：失败即同步停载——防迟到的起播在 unavailable 态继续出声
        webView.stopLoading()
        report(.timeout)
    }

    private func reportFailure() {
        webView?.stopLoading()
        report(.didFail)
    }

    private func report(_ outcome: VideoPlaybackLogic.NavigationOutcome) {
        guard !closed else { return }
        closed = true
        onOutcome(outcome)
    }
}
