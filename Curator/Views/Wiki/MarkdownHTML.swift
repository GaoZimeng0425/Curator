import cmark_gfm
import cmark_gfm_extensions
import Foundation
import SwiftUI

// MARK: - 正文 Markdown → HTML（GitHub 同款 cmark-gfm）

//
// README 大量混写原生 HTML（徽章 <img>、<p align>、<details>、<picture>、<table>），
// 自写解析器追不上长尾——直接用 GitHub 渲染管线的 cmark-gfm 转换，原生 HTML 原样透传，
// 交 WKWebView 呈现（MarkdownBodyView）。
// 安全三层：tagfilter 扩展转义 <script>/<iframe>/<style> 等标签；文档 CSP 禁一切脚本、
// 框架与外链样式；视图层关内容 JS 并拦下全部导航，点出的链接只交系统浏览器。

nonisolated enum MarkdownHTML {
    /// 正文根节点 id：量高脚本与主题 CSS 都锚在它上面。
    static let rootID = "curator-body"
    /// 量高回报的消息通道名（WKScriptMessageHandler）。
    static let heightMessageName = "curatorBodyHeight"

    // MARK: 转换

    /// GitHub 渲染管线同款扩展：表格/删除线/自动链接/任务列表 + tagfilter。
    private static let extensionNames = ["table", "strikethrough", "autolink", "tasklist", "tagfilter"]

    /// Markdown → HTML 片段。UNSAFE = 原生 HTML 原样透传（不开会被换成注释），脚本类标签
    /// 交 tagfilter 转义；base 为 GitHub raw 基准时，根相对路径钉到仓库根。
    static func fragment(from markdown: String, base: URL? = nil) -> String {
        cmark_gfm_core_extensions_ensure_registered()
        let options = CMARK_OPT_UNSAFE | CMARK_OPT_FOOTNOTES
        guard let parser = cmark_parser_new(options) else { return preformatted(markdown) }
        defer { cmark_parser_free(parser) }
        for name in extensionNames {
            if let syntaxExtension = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, syntaxExtension)
            }
        }
        cmark_parser_feed(parser, markdown, markdown.utf8.count)
        guard let document = cmark_parser_finish(parser) else { return preformatted(markdown) }
        defer { cmark_node_free(document) }
        guard let rendered = cmark_render_html(document, options, cmark_parser_get_syntax_extensions(parser)) else {
            return preformatted(markdown)
        }
        defer { free(rendered) }
        return anchoringRootRelativePaths(String(cString: rendered), base: base)
    }

    /// GitHub README 里 `/docs/a.png` 指仓库根（GitHub 页面如此解析），按 raw 基准却会落到
    /// raw.githubusercontent.com 站点根——把 src/href/srcset 的根相对值改写成基准下的绝对地址。
    static func anchoringRootRelativePaths(_ html: String, base: URL?) -> String {
        guard let base, isGitHubRawBase(base) else { return html }
        let rootRelative = #/(\s(?:src|href|srcset)\s*=\s*)(["'])/(?!/)/#.ignoresCase()
        return html.replacing(rootRelative) { match in
            "\(match.output.1)\(match.output.2)\(base.absoluteString)"
        }
    }

    /// 转换失败的兜底：原文转义后等宽呈现，永不丢字。
    private static func preformatted(_ markdown: String) -> String {
        let escaped = markdown
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return "<pre>\(escaped)</pre>"
    }

    // MARK: 相对路径基准

    /// 正文相对路径的解析基准。GitHub 仓库条目：图片等资源走 raw.githubusercontent.com 的
    /// HEAD（= 默认分支），与 GitHub 页面上 README 的解析同效；其它 http(s) 条目以原页面为基准。
    static func baseURL(for sourceURL: String?) -> URL? {
        guard
            let text = sourceURL?.trimmingCharacters(in: .whitespacesAndNewlines),
            let url = URL(string: text),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https"
        else { return nil }
        if let repo = GitHubRepoDetection.repoRef(from: url) {
            return URL(string: "https://raw.githubusercontent.com/\(repo.owner)/\(repo.repo)/HEAD/")
        }
        return url
    }

    /// 点中的链接若落在 raw 基准之下（README 相对链接被解析过去的），换成 github.com 的
    /// blob 页——浏览器里看渲染页而非源文件；写死的其它 raw 链接（如安装脚本）原样不动。
    static func browsableURL(for url: URL, base: URL?) -> URL {
        guard let base, isGitHubRawBase(base) else { return url }
        let prefix = base.absoluteString
        let target = url.absoluteString
        guard target.hasPrefix(prefix) else { return url }
        // pathComponents = ["/", owner, repo, "HEAD"]
        let repoPath = base.pathComponents.dropFirst().prefix(2).joined(separator: "/")
        return URL(string: "https://github.com/\(repoPath)/blob/HEAD/" + target.dropFirst(prefix.count)) ?? url
    }

    private static func isGitHubRawBase(_ base: URL) -> Bool {
        base.host?.lowercased() == "raw.githubusercontent.com"
    }

    // MARK: 导航裁决

    /// Wiki 页里条目引用渲染成的链接：`curator-item://<8 位 id>`（WikiPageRender）
    static let itemLinkScheme = "curator-item"
    /// Wiki 页互链渲染成的链接：`curator-wiki://page/<percent-encoded-slug>`（中文 slug 放 path 避开 host 编码坑）
    static let wikiLinkScheme = "curator-wiki"

    static func wikiPageURL(slug: String) -> URL? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        guard let encoded = slug.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "\(wikiLinkScheme)://page/\(encoded)")
    }

    static func wikiPageSlug(from url: URL) -> String? {
        guard url.scheme?.lowercased() == wikiLinkScheme else { return nil }
        let slug = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        guard !slug.isEmpty, slug != "/" else { return nil }
        return slug
    }

    enum NavigationDecision: Equatable {
        case allow
        case cancel
        case openExternally(URL)
    }

    /// 正文 WebView 只认两种导航：自己发起的首载（放行）与用户点链接（交系统浏览器）。
    /// 元刷新、表单提交、页内锚点（正文自身不滚动，跳不过去）一律拦下。
    static func navigationDecision(
        url: URL?,
        isLinkActivation: Bool,
        isPendingDocumentLoad: Bool,
        documentURL: URL?,
        base: URL?
    ) -> NavigationDecision {
        guard isLinkActivation else { return isPendingDocumentLoad ? .allow : .cancel }
        let allowedSchemes = ["http", "https", "mailto", itemLinkScheme, wikiLinkScheme]
        guard
            let url,
            let scheme = url.scheme?.lowercased(), allowedSchemes.contains(scheme),
            !isInPageAnchor(url, documentURL: documentURL)
        else { return .cancel }
        return .openExternally(browsableURL(for: url, base: base))
    }

    private static func isInPageAnchor(_ url: URL, documentURL: URL?) -> Bool {
        guard url.fragment != nil, let documentURL else { return false }
        return withoutFragment(url) == withoutFragment(documentURL)
    }

    private static func withoutFragment(_ url: URL) -> Substring {
        let text = url.absoluteString
        return text.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? Substring(text)
    }

    // MARK: 文档

    /// 只许外取图片与媒体（徽章/截图/演示视频）；内联样式放行给主题与 README 自带的 style 属性。
    /// 不写 script-src：回落 default-src 'none'，页面脚本一律不载。
    static let contentSecurityPolicy =
        "default-src 'none'; img-src https: http: data:; media-src https: http:; style-src 'unsafe-inline'"

    static func document(body fragment: String) -> String {
        """
        <!doctype html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        <style>\(theme)</style>
        </head><body><article id="\(rootID)">\(fragment)</article></body></html>
        """
    }

    /// 量高脚本（应用注入、走隔离世界，不受内容 JS 开关与 CSP 约束）：根节点尺寸一变就回报
    /// 高度——图片陆续加载、details 展开、列宽变化都会触发。首帧尚未拿到列宽时的读数丢弃。
    static let heightReportingScript = """
    (() => {
      const root = document.getElementById('\(rootID)');
      if (!root) { return; }
      let last = -1;
      const report = () => {
        if (document.documentElement.clientWidth < 40) { return; }
        const height = Math.ceil(root.getBoundingClientRect().height);
        if (height === last) { return; }
        last = height;
        window.webkit.messageHandlers.\(heightMessageName).postMessage(height);
      };
      new ResizeObserver(report).observe(root);
      window.addEventListener('load', report);
      report();
    })();
    """

    // MARK: 主题

    /// 主题 CSS：颜色取自 Design 双色数值（浅/深各渲染一套 CSS 变量，跟随系统外观切换），
    /// 字阶对齐系统正文密度；代码块与表格自动换行而非横向滚动——正文滚轮整体交给外层详情页。
    static let theme: String = {
        typealias PairValues = Design.Palette.PairValues
        typealias Fonts = Design.Font
        typealias Space = Design.Spacing
        typealias Radius = Design.Radius

        func vars(_ light: Bool) -> String {
            func c(_ pair: Design.Palette.Pair, _ alpha: Double? = nil) -> String {
                css(pair, light: light, alphaOverride: alpha)
            }
            return """
            --ink: \(c(PairValues.ink)); --ink-2: \(c(PairValues.inkSecondary)); --ink-3: \(c(PairValues.inkTertiary));
            --accent: \(c(PairValues.accent));
            --sel: \(c(PairValues.accent, 0.22));
            --raised: \(c(PairValues.codeSheet)); --hairline: \(c(PairValues.hairline)); --hairline-strong: \(c(PairValues.hairlineStrong));
            \(MarkdownImageLoading.variables(
                base: c(PairValues.imagePlaceholder),
                spinner: c(PairValues.inkTertiary),
                text: c(PairValues.inkSecondary)
            ))
            """
        }
        return """
        :root { color-scheme: light dark; \(vars(true)) }
        @media (prefers-color-scheme: dark) { :root { \(vars(false)) } }
        html, body { margin: 0; padding: 0; background: transparent; }
        body {
          color: var(--ink);
          font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", sans-serif;
          font-size: \(px(Fonts.markdownBodySize)); line-height: \(number(Fonts.markdownLineHeight));
          -webkit-font-smoothing: antialiased; -webkit-text-size-adjust: none; overflow-wrap: break-word;
          /* 两侧内缩 quoteHang：WebView 在 SwiftUI 侧外扩同样的量，正文文字仍落在阅读列左边缘，
             引用块竖线挂进这段空白（§5.0 P2） */
          padding: 0 \(px(Design.Metrics.quoteHang));
        }
        #\(rootID) { display: flow-root; }
        #\(rootID) > :first-child { margin-top: 0 !important; }
        #\(rootID) > :last-child { margin-bottom: 0 !important; }
        ::selection { background: var(--sel); }
        p, blockquote, ul, ol, dl, table, pre, details, figure { margin: 0 0 \(px(Space.md)); }
        /* 苹果阅读风（2026-11-15）：标题靠字号与留白分层，不画下划线；分隔线极淡；
           引用灰条、表格只留横向细线、代码块无描边——不再是 GitHub 网页样式 */
        h1, h2, h3, h4, h5, h6 { margin: \(px(Space.xl)) 0 \(px(Space.sm)); color: var(--ink); font-weight: 600; line-height: 1.3; }
        h1 { font-size: \(px(Fonts.markdownH1Size)); }
        h2 { font-size: \(px(Fonts.markdownH2Size)); }
        h3 { font-size: \(px(Fonts.markdownH3Size)); }
        h4, h5, h6 { font-size: \(px(Fonts.markdownH3Size)); }
        h6 { color: var(--ink-3); }
        a { color: var(--accent); text-decoration: none; }
        a:hover { text-decoration: underline; }
        b, strong { color: var(--ink); font-weight: 600; }
        del { color: var(--ink-3); }
        img, video { max-width: 100%; box-sizing: content-box; }
        a img { border: 0; }
        \(MarkdownImageLoading.style)
        code, kbd, pre, samp { font-family: ui-monospace, "SF Mono", Menlo, monospace; }
        code {
          font-size: \(px(Fonts.codeSize)); padding: .15em .4em; color: var(--ink);
          background: var(--raised); border-radius: \(px(Radius.sm));
        }
        pre {
          font-size: \(px(Fonts.codeSize)); line-height: 1.5; padding: \(px(Space.md)); color: var(--ink);
          background: var(--raised); border-radius: \(px(Radius.md));
          white-space: pre-wrap; overflow-wrap: anywhere;
        }
        pre code { padding: 0; background: none; border-radius: 0; font-size: inherit; }
        blockquote {
          margin-left: -\(px(Design.Metrics.quoteHang));
          padding: 0 0 0 \(px(Design.Metrics.quoteHang - Design.Metrics.quoteGuideWidth)); color: var(--ink-2);
          border-left: \(px(Design.Metrics.quoteGuideWidth)) solid var(--hairline-strong);
        }
        hr { height: 1px; margin: \(px(Space.xl)) 0; border: 0; background: var(--hairline); }
        ul, ol { padding-left: 2em; }
        li + li { margin-top: .25em; }
        li > ul, li > ol { margin: .25em 0 0; }
        li:has(> input[type="checkbox"]) { list-style: none; }
        li > input[type="checkbox"] { margin: 0 .4em 0 -1.4em; vertical-align: middle; accent-color: var(--accent); }
        table { border-collapse: collapse; border-spacing: 0; max-width: 100%; }
        /* 单元格不许「任意处断行」：overflow-wrap:anywhere 会把每列的最小宽度压到一个字，
           长内容的列吃掉全部宽度、短列只剩一个字宽（2026-12-01 用户：「做法」列只能显示 1 个字）。
           正常断行 + 每列至少 5em，长的那列自己换行 */
        th, td {
          padding: 6px 12px 6px 0; text-align: left; vertical-align: top;
          border-bottom: 1px solid var(--hairline); overflow-wrap: break-word; min-width: 5em;
        }
        th { color: var(--ink); font-weight: 600; border-bottom-color: var(--hairline-strong); }
        kbd {
          display: inline-block; padding: 2px 5px; font-size: 11px; line-height: 1; color: var(--ink);
          background: var(--raised); border: 1px solid var(--hairline-strong); border-radius: \(px(Radius.sm));
          box-shadow: inset 0 -1px 0 var(--hairline-strong); vertical-align: middle;
        }
        summary { cursor: pointer; color: var(--ink); }
        details[open] > summary { margin-bottom: \(px(Space.sm)); }
        .footnotes { font-size: \(px(Fonts.codeSize)); color: var(--ink-3); }
        """
    }()

    private static func css(_ pair: Design.Palette.Pair, light: Bool, alphaOverride: Double? = nil) -> String {
        let hex = light ? pair.light : pair.dark
        let alpha = light ? (alphaOverride ?? pair.lightAlpha) : (alphaOverride ?? pair.darkAlpha)
        let channel = { (value: UInt32) in Int(value) }
        return "rgba(\(channel((hex >> 16) & 0xFF)), \(channel((hex >> 8) & 0xFF)), \(channel(hex & 0xFF)), \(number(CGFloat(alpha))))"
    }

    private static func px(_ value: CGFloat) -> String {
        number(value) + "px"
    }

    private static func number(_ value: CGFloat) -> String {
        String(format: "%g", Double(value))
    }
}
