import Foundation
import WebKit

// MARK: - App 内正文提取（离屏 WKWebView + 共享提取 bundle）

// App 拿到 URL 自己「发起请求拿正文」：离屏 WKWebView 加载页面（JS 开、
// 非持久化存储——不沾任何登录态，隔离于 MarkdownWebViewPool 与原文查看器），
// 页面落定后注入 extractor-bundle.js 执行——该 bundle 由 scripts/build-extractor.sh
// 从 extractor/content/extractor.ts 打包而来（提取引擎唯一规格源；浏览器扩展壳
// 已于 2026-11-22 删除，引擎独立成 extractor/ 包）：Readability 打分、turndown
// 转 markdown、微信 data-src 懒图、64 字下限全部同源。任何一步失败/超时 → nil：
// 静默降级为链接条目。

/// 提取产物：正文 markdown + 尽力而为的标题（编排层只补空缺）。
/// nonisolated：纯值 DTO，非隔离测试面（解码纯逻辑）可直接断言其字段。
nonisolated struct ArticleExtraction: Equatable {
    var title: String?
    var body: String
}

/// 提取端口：WikiCaptureService 注入消费，单测以 stub 替身。
protocol ArticleExtracting {
    /// 设置里有没有开着正文提取；关着时 extract 恒为 nil，界面要能说出是这个原因
    var isExtractionEnabled: Bool { get }
    func extract(_ url: URL) async -> ArticleExtraction?
}

extension ArticleExtracting {
    var isExtractionEnabled: Bool {
        true
    }
}

@MainActor
final class WebArticleExtractor: ArticleExtracting {
    /// 离屏加载预算（秒）：didFinish / 失败 / 超时三路竞速的截止线。
    static let loadTimeoutSeconds: Double = 8
    /// didFinish 后的沉降（毫秒）：SPA 首帧后脚本还要填内容。
    static let settleMilliseconds: Double = 500
    /// 总预算（秒）：load + 沉降 + 提取的硬顶；JS 侧另有 3s 提取守卫。
    static let totalBudgetSeconds: Double = 12

    /// 运行时开关（设置面板「App 内正文提取」，默认开）；关掉即回「只抓元数据」现状。
    var isEnabled: () -> Bool

    init(isEnabled: @escaping () -> Bool = { ArticleExtractorLogic.extractionEnabled() }) {
        self.isEnabled = isEnabled
    }

    var isExtractionEnabled: Bool {
        isEnabled()
    }

    func extract(_ url: URL) async -> ArticleExtraction? {
        guard isEnabled(), ArticleExtractorLogic.shouldExtract(url),
              let js = Self.bundleSource else { return nil }
        return await withTaskGroup(of: ArticleExtraction?.self) { group in
            group.addTask { await Self.pipeline(url: url, js: js) }
            group.addTask {
                try? await Task.sleep(for: .seconds(Self.totalBudgetSeconds))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // MARK: 私有

    /// 单次提取流水线：新开离屏 WKWebView → load 竞速 → 沉降 → 注入 bundle 执行。
    /// 每次独立实例（照原文查看器的隔离配方），不进任何 WebView 池。
    private static func pipeline(url: URL, js: String) async -> ArticleExtraction? {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: config)
        let observer = PageLoadObserver()
        webView.navigationDelegate = observer
        defer { webView.stopLoading(); webView.navigationDelegate = nil }

        let finished = await withCheckedContinuation { continuation in
            observer.load(url: url, into: webView, timeoutSeconds: loadTimeoutSeconds) { continuation.resume(returning: $0) }
        }
        guard finished else { return nil }
        try? await Task.sleep(for: .milliseconds(settleMilliseconds))
        // bundle 定义 window.__curatorExtractArticle()（同步返回 JSON 串|null——
        // 不能返回 Promise：evaluateJavaScript 桥接不了 Promise 对象，实测报
        // "result of an unsupported type"，2026-11-21 热键无正文的根因）。
        // 同一次求值里定义并调用；超时保护由外层总预算竞速承担。
        let raw = try? await webView.evaluateJavaScript("\(js)\nwindow.__curatorExtractArticle()")
        return ArticleExtractorLogic.decode(raw)
    }

    /// 提取 bundle（构建期由 scripts/build-extractor.sh 产出并随包携带）；读不到即关闭提取。
    private static let bundleSource: String? = {
        guard let url = Bundle.main.url(forResource: "extractor-bundle", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8), !source.isEmpty
        else { return nil }
        return source
    }()
}

// MARK: - 纯逻辑（单测面：URL 门控 / 结果解码 / 开关默认值）

nonisolated enum ArticleExtractorLogic {
    /// 提取开关的 UserDefaults 键（设置面板 Toggle 同键）。
    static let enabledDefaultsKey = "curator.article-extraction.enabled"

    static func extractionEnabled(defaults: UserDefaults = .standard) -> Bool {
        // 没存过 = 默认开；存过按存的来
        defaults.object(forKey: enabledDefaultsKey) == nil || defaults.bool(forKey: enabledDefaultsKey)
    }

    /// 提取门控：仅 http(s)。B 站视频页跳过——已有 view API 专用补全路径，
    /// 正文对视频条目无意义（b23 短链同理，MetadataFetcher 会先归一到 canonical）。
    static func shouldExtract(_ url: URL) -> Bool {
        guard url.scheme == "http" || url.scheme == "https" else { return false }
        return BilibiliVideoLink.bvid(fromDirect: url) == nil && !BilibiliVideoLink.isShortLink(url)
    }

    /// bundle 产物的 JSON 形状：{title: string|null, body: string|null, faviconUrl: string|null}。
    /// body 为 null（Readability 拒绝/64 字下限/守卫超时，判定都在 JS 侧同源完成）→ 整体 nil。
    /// faviconUrl 弃用：App 侧 favicon 走 MetadataFetcher 的既有独立口径。
    static func decode(_ raw: Any?) -> ArticleExtraction? {
        guard let json = raw as? String, let data = json.data(using: .utf8) else { return nil }
        struct Wire: Decodable {
            let title: String?
            let body: String?
        }
        guard let wire = try? JSONDecoder().decode(Wire.self, from: data),
              let body = wire.body?.trimmingCharacters(in: .whitespacesAndNewlines),
              !body.isEmpty
        else { return nil }
        let title = wire.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ArticleExtraction(title: title?.isEmpty == true ? nil : title, body: body)
    }
}

// MARK: - 页面落定观察（didFinish / 失败 / 超时三路竞速）

private final class PageLoadObserver: NSObject, WKNavigationDelegate {
    private var finish: ((Bool) -> Void)?
    private var timeoutTask: Task<Void, Never>?
    private var isDone = false

    func load(url: URL, into webView: WKWebView, timeoutSeconds: Double, completion: @escaping (Bool) -> Void) {
        finish = completion
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            self?.done(false)
        }
        webView.load(URLRequest(url: url))
    }

    private func done(_ succeeded: Bool) {
        guard !isDone else { return }
        isDone = true
        timeoutTask?.cancel()
        finish?(succeeded)
        finish = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        done(true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        done(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        done(false)
    }
}
