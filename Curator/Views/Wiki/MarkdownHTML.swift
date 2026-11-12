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
        guard
            let url,
            let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme),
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

    /// 主题 CSS：颜色、字号、间距、圆角全部取自 Design 令牌，与原生界面同源。
    /// 代码块与表格自动换行而非横向滚动——正文滚轮整体交给外层详情页。
    static let theme: String = {
        typealias Palette = Design.Palette
        typealias Fonts = Design.Font
        typealias Space = Design.Spacing
        typealias Radius = Design.Radius
        return """
        :root { color-scheme: dark; }
        html, body { margin: 0; padding: 0; background: \(css(Palette.background)); }
        body {
          color: \(css(Palette.inkSecondary));
          font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", sans-serif;
          font-size: \(px(Fonts.markdownBodySize)); line-height: \(number(Fonts.markdownLineHeight));
          -webkit-font-smoothing: antialiased; -webkit-text-size-adjust: none; overflow-wrap: break-word;
        }
        #\(rootID) { display: flow-root; }
        #\(rootID) > :first-child { margin-top: 0 !important; }
        #\(rootID) > :last-child { margin-bottom: 0 !important; }
        ::selection { background: \(css(Palette.selection)); }
        p, blockquote, ul, ol, dl, table, pre, details, figure { margin: 0 0 \(px(Space.md)); }
        h1, h2, h3, h4, h5, h6 { margin: \(px(Space.xl)) 0 \(px(Space.md)); color: \(css(Palette.ink)); font-weight: 600; line-height: 1.3; }
        h1 { font-size: \(px(Fonts.markdownH1Size)); padding-bottom: .3em; border-bottom: 1px solid \(css(Palette.hairlineStrong)); }
        h2 { font-size: \(px(Fonts.markdownH2Size)); padding-bottom: .3em; border-bottom: 1px solid \(css(Palette.hairline)); }
        h3 { font-size: \(px(Fonts.markdownH3Size)); }
        h4, h5, h6 { font-size: \(px(Fonts.markdownBodySize)); }
        h6 { color: \(css(Palette.inkTertiary)); }
        a { color: \(css(Palette.accent)); text-decoration: none; }
        a:hover { text-decoration: underline; }
        b, strong { color: \(css(Palette.ink)); font-weight: 600; }
        del { color: \(css(Palette.inkTertiary)); }
        img, video { max-width: 100%; box-sizing: content-box; }
        a img { border: 0; }
        code, kbd, pre, samp { font-family: ui-monospace, "SF Mono", Menlo, monospace; }
        code {
          font-size: \(px(Fonts.codeSize)); padding: .15em .4em; color: \(css(Palette.ink));
          background: \(css(Palette.raised)); border-radius: \(px(Radius.sm));
        }
        pre {
          font-size: \(px(Fonts.codeSize)); line-height: 1.5; padding: \(px(Space.md)); color: \(css(Palette.ink));
          background: \(css(Palette.raised)); border: 1px solid \(css(Palette.hairline)); border-radius: \(px(Radius.md));
          white-space: pre-wrap; overflow-wrap: anywhere;
        }
        pre code { padding: 0; background: none; border-radius: 0; font-size: inherit; }
        blockquote {
          padding: 0 \(px(Space.md)); color: \(css(Palette.inkSecondary));
          border-left: \(px(Design.Metrics.quoteGuideWidth)) solid \(css(Palette.accent.opacity(Design.Metrics.noteGuideOpacity)));
        }
        hr { height: 1px; margin: \(px(Space.xl)) 0; border: 0; background: \(css(Palette.hairlineStrong)); }
        ul, ol { padding-left: 2em; }
        li + li { margin-top: .25em; }
        li > ul, li > ol { margin: .25em 0 0; }
        li:has(> input[type="checkbox"]) { list-style: none; }
        li > input[type="checkbox"] { margin: 0 .4em 0 -1.4em; vertical-align: middle; accent-color: \(css(Palette.accent)); }
        table { border-collapse: collapse; border-spacing: 0; max-width: 100%; }
        th, td { padding: 6px 13px; border: 1px solid \(css(Palette.hairlineStrong)); overflow-wrap: anywhere; }
        th { color: \(css(Palette.ink)); font-weight: 600; }
        tr:nth-child(2n) td { background: \(css(Palette.sidebar)); }
        kbd {
          display: inline-block; padding: 2px 5px; font-size: 11px; line-height: 1; color: \(css(Palette.ink));
          background: \(css(Palette.raised)); border: 1px solid \(css(Palette.hairlineStrong)); border-radius: \(px(Radius.sm));
          box-shadow: inset 0 -1px 0 \(css(Palette.hairlineStrong)); vertical-align: middle;
        }
        summary { cursor: pointer; color: \(css(Palette.ink)); }
        details[open] > summary { margin-bottom: \(px(Space.sm)); }
        .footnotes { font-size: \(px(Fonts.codeSize)); color: \(css(Palette.inkTertiary)); }
        """
    }()

    private static func css(_ color: SwiftUI.Color) -> String {
        let resolved = color.resolve(in: EnvironmentValues())
        let channel = { (value: Float) in Int((min(max(value, 0), 1) * 255).rounded()) }
        return "rgba(\(channel(resolved.red)), \(channel(resolved.green)), \(channel(resolved.blue)), \(number(CGFloat(resolved.opacity))))"
    }

    private static func px(_ value: CGFloat) -> String {
        number(value) + "px"
    }

    private static func number(_ value: CGFloat) -> String {
        String(format: "%g", Double(value))
    }
}
