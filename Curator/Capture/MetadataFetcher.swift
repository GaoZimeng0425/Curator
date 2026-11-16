import Foundation
import Pulse

// MARK: - 记录器协议（沿 U1 PulseLog 模式）

/// 收录链路错误留痕协议：日志永远是旁路——不吞错、不改变调用方的 throws 语义，
/// 只保证「出问题时应用内可翻查」。抓取降级（favicon 独立失败等）留痕后不再上抛（NFR5）。
protocol CaptureLogging {
    func recordFailure(_ operation: String, error: any Error)
}

/// nfr-design Q2 决策沿用：收录链路错误统一留痕到 Pulse 本地日志库，
/// 只记错误等级、只写本地——不启用 Pulse 的任何网络留痕能力（NFR7.1 零网络）。
struct PulseCaptureLog: CaptureLogging {
    func recordFailure(_ operation: String, error: any Error) {
        LoggerStore.default.storeMessage(
            label: "Curator.Capture",
            level: .error,
            message: "\(operation) 失败: \(String(describing: error))",
            metadata: nil
        )
    }
}

// MARK: - 抓取产物与错误

/// 一次成功抓取的产物：title 必有（三级兜底保证），siteName/description/body/favicon 允许缺席——
/// 缺席语义由编排层落到「降级裸链接」或「仅无图标」（BR2.3/BR2.5）。
struct FetchedMetadata: Equatable {
    let title: String
    let siteName: String?
    let faviconData: Data?
    /// og:description / twitter:description / name=description；空白折叠、截 500 字符。
    let description: String?
    /// 正文 markdown：仅 GitHub API 分支产出（README 原文）；通用 HTML 路径恒 nil
    /// （NFR7.4 解析面只允许 head 区声明级提取，不做正文 DOM）。
    let body: String?

    init(title: String, siteName: String?, faviconData: Data?, description: String? = nil, body: String? = nil) {
        self.title = title
        self.siteName = siteName
        self.faviconData = faviconData
        self.description = description
        self.body = body
    }
}

/// 抓取失败：只区分到编排层需要的程度——大多数失败走同一条降级路径（BR2.3），
/// 字节封顶单列 case 是为了让「超限」在留痕里可辨认；终态 HTTP 码单列是
/// 因为 404/410 = 链接已死，编排层据此拒收而非降级落一条「域名壳」。
enum MetadataFetchError: Error, Equatable {
    case bodyTooLarge(byteCap: Int)
    case httpStatus(Int)
}

// MARK: - 抓取器端口

/// 编排层只依赖这个形状：测试注入桩、生产注入 MetadataFetcher——
/// u2 自有的唯一出网接口（契约 C2 dependencies 说明）。
protocol MetadataFetching {
    func fetch(_ url: URL) async throws -> FetchedMetadata
}

// MARK: - 实现

/// 全应用 U2 侧唯一出网点：会话工厂集中承载全部网络策略——
/// 两 GET 上限、GET-only、两层超时、字节封顶、禁页面资源加载（NFR7.3）。
/// 模块边界即安全边界：CaptureService/CaptureTypeInference 零网络 import。
final class MetadataFetcher: MetadataFetching {
    /// NFR7.3 容量界：HTML 8MB / favicon 1MB，与时间界（资源级 15s 硬切）互补双轴。
    static let htmlByteCap = 8 * 1024 * 1024
    static let faviconByteCap = 1024 * 1024
    /// 重定向环的保险丝：真实站点链路远短于此，封顶只为防恶意环拖住收录窗口。
    static let maxRedirectHops = 5

    private let session: URLSession
    private let logger: any CaptureLogging

    init(
        session: URLSession = URLSession(configuration: MetadataFetcher.makeSessionConfiguration()),
        logger: any CaptureLogging = PulseCaptureLog()
    ) {
        self.session = session
        self.logger = logger
    }

    /// 会话工厂：两层超时口径（nfr-design 评审 R-01 修正）。
    /// 实测（2026-11-04，本机到 github.com）：首字节 0.4s，但 ~500KB 页面全量下载需 ~4s，
    /// 旧口径资源级 4s 会在最后 5% 被硬切 → 抓取失败、标题回退域名。
    /// 新口径：请求级 8s（空闲快失败）+ 资源级 15s（单 GET 含重定向链的硬上界）。
    static func makeSessionConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 15
        // 为什么禁缓存：抓取窗口要的是站点当下状态，缓存命中会让超时/降级口径失真
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return config
    }

    /// BR2.3/BR2.5：HTML GET → head 区提取 → favicon GET；
    /// favicon 失败独立降级（无图标不阻断），HTML 失败上抛交编排层降级裸链接。
    /// GitHub 仓库页先走 API 分支（名字/描述/README 正文三件一次拿全），
    /// API 不可用（限流/网络/形状不对）回落通用 HTML 路径——行为不劣于既有口径。
    func fetch(_ url: URL) async throws -> FetchedMetadata {
        if let repo = GitHubRepoDetection.repoRef(from: url),
           let metadata = try? await fetchGitHubRepo(repo, page: url)
        {
            return metadata
        }
        return try await fetchGeneric(url)
    }

    private func fetchGeneric(_ url: URL) async throws -> FetchedMetadata {
        let (htmlBytes, _) = try await get(url, cap: Self.htmlByteCap)
        // 为什么用 lossy 解码而不是可失败 init：畸形字节只许打碎个别字符，
        // 不许让整页抓取失败走降级（NFR5 降级只留给真正的传输失败）
        // swiftlint:disable:next optional_data_string_conversion
        let head = HeadMetadataParser.headRegion(of: String(decoding: htmlBytes, as: UTF8.self))
        // title 三级兜底保证非空：og:title → <title> → host/URL
        let title = HeadMetadataParser.metaContent(in: head, property: "og:title")
            ?? HeadMetadataParser.titleText(in: head)
            ?? url.host ?? url.absoluteString
        let siteName = HeadMetadataParser.metaContent(in: head, property: "og:site_name")
        let description = HeadMetadataParser.descriptionFrom(head: head)
        let faviconData = await fetchFavicon(declaredIn: head, page: url)
        return FetchedMetadata(title: title, siteName: siteName, faviconData: faviconData, description: description)
    }

    // MARK: GitHub API 分支（2026-11-04 需求：收录 GitHub 仓库带全名字/描述/正文）

    /// repo 元数据 JSON 字节封顶（远小于 HTML 页；防代理/限流页回大响应）。
    static let githubJSONByteCap = 1024 * 1024
    /// README 上限：绝大多数 <100KB，2MB 只挡异常巨型文件。
    static let readmeByteCap = 2 * 1024 * 1024

    /// GitHub 分支三 GET：repo 元数据（title/description）→ README（正文，独立降级）
    /// → favicon（沿用独立降级）。全部经 `get()` 收口：GET-only/重定向封顶/字节封顶同口径。
    private func fetchGitHubRepo(_ repo: GitHubRepoDetection.RepoRef, page: URL) async throws -> FetchedMetadata {
        guard
            let repoURL = GitHubRepoDetection.apiURL(for: repo),
            let readmeURL = GitHubRepoDetection.readmeURL(for: repo)
        else { throw URLError(.badURL) }
        // GET 1：repo 元数据——失败上抛，调用方回落通用路径
        let (jsonBytes, _) = try await get(repoURL, cap: Self.githubJSONByteCap)
        guard
            let info = try? JSONDecoder().decode(GitHubRepoInfo.self, from: jsonBytes),
            let fullName = info.fullName?.nonEmpty
        else { throw URLError(.badServerResponse) }
        // GET 2：README——独立降级，没正文不拖垮条目
        var body: String?
        do {
            let (readmeBytes, _) = try await get(readmeURL, cap: Self.readmeByteCap)
            body = Self.readmeMarkdown(from: readmeBytes)
        } catch {
            logger.recordFailure("GitHub README \(repo.owner)/\(repo.repo)", error: error)
        }
        // GET 3：favicon（github.com/o/r → /favicon.ico，无声明回退站点根）
        let faviconData = await fetchFavicon(declaredIn: "", page: page)
        return FetchedMetadata(
            title: fullName,
            siteName: "GitHub",
            faviconData: faviconData,
            description: info.description?.nonEmpty,
            body: body
        )
    }

    /// README 响应信封 `{"content": "<base64>", "encoding": "base64"}`——
    /// GitHub 的 base64 每 60 字符插换行，解码前先摊平。
    static func readmeMarkdown(from data: Data) -> String? {
        struct Envelope: Decodable {
            let content: String
            let encoding: String?
        }
        guard
            let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
            envelope.encoding == "base64"
        else { return nil }
        let flattened = envelope.content.filter { !$0.isNewline }
        guard
            let decoded = Data(base64Encoded: flattened),
            let markdown = String(data: decoded, encoding: .utf8),
            markdown.nonEmpty != nil
        else { return nil }
        return markdown
    }

    /// favicon URL：优先 head 里的图标声明，未声明回退站点根 /favicon.ico。
    private static func faviconURL(declaredIn head: String, page: URL) -> URL? {
        if let href = HeadMetadataParser.faviconLink(in: head) {
            return URL(string: href, relativeTo: page)?.absoluteURL
        }
        guard var components = URLComponents(url: page, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/favicon.ico"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private func fetchFavicon(declaredIn head: String, page: URL) async -> Data? {
        guard let faviconURL = Self.faviconURL(declaredIn: head, page: page) else { return nil }
        do {
            let (data, _) = try await get(faviconURL, cap: Self.faviconByteCap)
            return data
        } catch {
            // 独立降级（NFR5）：图标缺席不拖垮条目，但必须留痕不哑错
            logger.recordFailure("favicon 抓取 \(faviconURL.absoluteString)", error: error)
            return nil
        }
    }

    /// 单个 GET 的统一收口：GET-only、重定向链、状态码闸门、字节封顶全在这里，
    /// 任何新抓取需求只能经此函数出网（两 GET 上限由此可审计）。
    /// 生产环境系统在单 task 内自动跟随跳转（15s 资源超时罩整条链）；此处的手动
    /// 逐跳跟随只为「系统把 3xx 交回调用方」的会话形态兜底——两条路径都算同一逻辑 GET。
    private func get(_ url: URL, cap: Int) async throws -> (Data, HTTPURLResponse) {
        var currentURL = url
        // 跳数封顶防环：超过即按失败降级，恶意重定向环不能拖住收录窗口
        for _ in 0 ... Self.maxRedirectHops {
            let (body, http) = try await getOnce(currentURL, cap: cap)
            if let next = Self.redirectTarget(from: http, current: currentURL) {
                currentURL = next
                continue
            }
            guard (200 ..< 300).contains(http.statusCode) else {
                throw MetadataFetchError.httpStatus(http.statusCode)
            }
            return (body, http)
        }
        throw URLError(.badServerResponse)
    }

    /// 3xx + Location → 同链跳转目标；缺任一则非跳转（按最终响应交给状态闸门）。
    private static func redirectTarget(from http: HTTPURLResponse, current: URL) -> URL? {
        guard
            (300 ..< 400).contains(http.statusCode),
            let location = http.value(forHTTPHeaderField: "Location")
        else { return nil }
        return URL(string: location, relativeTo: current)?.absoluteURL
    }

    /// 一次物理 GET（不含跳转判定）：状态闸门留给调用方，这里只管取回与封顶。
    private func getOnce(_ url: URL, cap: Int) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        // 显式钉死 GET：出网边界不靠 URLRequest 的默认值成立（NFR7.3 可审计）
        request.httpMethod = "GET"
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        // 声明长度预检：消费正文前即拒绝超限体，防滴流响应把内存当缓冲池
        if http.expectedContentLength > Int64(cap) {
            throw MetadataFetchError.bodyTooLarge(byteCap: cap)
        }
        var body = Data()
        body.reserveCapacity(
            http.expectedContentLength > 0
                ? Int(min(http.expectedContentLength, Int64(cap))) : 1024
        )
        // 流式计数封顶：逐字节累计，越界即弃读（迭代器释放即取消任务）；
        // 时间兜底由资源级 15s 硬切保证——双轴任一触发都按失败降级
        for try await byte in bytes {
            body.append(byte)
            if body.count > cap {
                throw MetadataFetchError.bodyTooLarge(byteCap: cap)
            }
        }
        return (body, http)
    }
}

// MARK: - GitHub 仓库 URL 识别（API 分支路由）

/// github.com/{owner}/{repo}（深路径归一到仓库根、www 与 .git 后缀容忍）；
/// 已知导航前缀（features/topics/…）不认仓库，走通用 HTML 路径。
nonisolated enum GitHubRepoDetection {
    struct RepoRef: Equatable {
        let owner: String
        let repo: String
    }

    /// github.com/features/actions 这类导航路径的首段清单（小写）。
    static let nonRepoFirstSegments: Set<String> = [
        "about", "apps", "business", "codespaces", "collections", "enterprise", "events",
        "explore", "features", "gist", "issues", "login", "marketplace", "new", "nonprofit",
        "notifications", "open-source", "orgs", "pricing", "pulls", "readme", "security",
        "settings", "sponsors", "signup", "site", "sso", "topics", "watch",
    ]

    static func repoRef(from url: URL) -> RepoRef? {
        guard
            let host = url.host?.lowercased(),
            host == "github.com" || host == "www.github.com"
        else { return nil }
        let segments = url.path.split(separator: "/").map(String.init)
        guard segments.count >= 2 else { return nil }
        let owner = segments[0].lowercased()
        guard !nonRepoFirstSegments.contains(owner) else { return nil }
        var repo = segments[1]
        if repo.hasSuffix(".git") {
            repo.removeLast(4)
        }
        guard !owner.isEmpty, !repo.isEmpty else { return nil }
        return RepoRef(owner: owner, repo: repo)
    }

    static func apiURL(for repo: RepoRef) -> URL? {
        URL(string: "https://api.github.com/repos/\(repo.owner)/\(repo.repo)")
    }

    static func readmeURL(for repo: RepoRef) -> URL? {
        URL(string: "https://api.github.com/repos/\(repo.owner)/\(repo.repo)/readme")
    }
}

/// api.github.com/repos 响应的最小投影：只取收录需要的两字段。
private struct GitHubRepoInfo: Decodable {
    let fullName: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case description
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - head 区字符串级提取（NFR7.4 解析面）

/// 无 DOM 遍历、无脚本求值：收录只需要三个声明，上完整 HTML 解析器是给攻击面开门。
/// 所有查找用大小写不敏感的 range 检索，索引在原串上取值，值本身保留原始大小写。
/// nonisolated：纯字符串函数，网格预览图在后台 actor 里解析，不回主线程
nonisolated enum HeadMetadataParser {
    /// 只看 head 区：正文里出现的伪 meta / 伪标题噪声天然被排除；
    /// 畸形页无显式边界时整页兜底扫描，宁可多扫不可漏找。
    static func headRegion(of html: String) -> String {
        let open = html.range(of: "<head>", options: [.caseInsensitive])
            ?? html.range(of: "<head ", options: [.caseInsensitive])
        guard
            let open, open.upperBound < html.endIndex,
            let close = html.range(of: "</head>", options: [.caseInsensitive]),
            close.upperBound > open.lowerBound else { return html }
        return String(html[open.lowerBound ..< close.upperBound])
    }

    /// og:description → twitter:description → name=description；空白折叠、截 500。
    static func descriptionFrom(head: String) -> String? {
        let raw = metaContent(in: head, property: "og:description")
            ?? metaContent(in: head, property: "twitter:description")
            ?? metaNameContent(in: head, name: "description")
        guard let raw else { return nil }
        let collapsed = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(500))
    }

    /// `<meta name="X" ... content="Y">`（description 常见形态）
    static func metaNameContent(in head: String, name: String) -> String? {
        for quote in ["\"", "'"] {
            let needle = "name=\(quote)\(name)\(quote)"
            guard let hit = head.range(of: needle, options: [.caseInsensitive]), let tag = enclosingTag(around: hit, in: head) else { continue }
            if let value = attributeValue(named: "content", in: tag) {
                return value
            }
        }
        return nil
    }

    /// `<meta property="X" ... content="Y">`：不假设属性顺序与引号风格。
    static func metaContent(in head: String, property: String) -> String? {
        for quote in ["\"", "'"] {
            let needle = "property=\(quote)\(property)\(quote)"
            guard let hit = head.range(of: needle, options: [.caseInsensitive]), let tag = enclosingTag(around: hit, in: head) else { continue }
            if let value = attributeValue(named: "content", in: tag) {
                return value
            }
        }
        return nil
    }

    /// `<title>` 文本：og:title 缺席时的兜底。
    static func titleText(in head: String) -> String? {
        guard let open = head.range(of: "<title", options: [.caseInsensitive]), let tagClose = head.range(of: ">", range: open.upperBound ..< head.endIndex),
              let end = head.range(
                  of: "</title>", options: [.caseInsensitive], range: tagClose.upperBound ..< head.endIndex
              )
        else { return nil }
        let raw = String(head[tagClose.upperBound ..< end.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? nil : unescape(raw)
    }

    /// 网页预览图（网格卡片用）：og:image:secure_url → og:image → twitter:image(:src)，
    /// 相对地址按页面解析为绝对地址；只认 http(s)，data:/javascript: 等一律不要。
    static func previewImageURL(in head: String, page: URL) -> URL? {
        let candidates = [
            metaContent(in: head, property: "og:image:secure_url"),
            metaContent(in: head, property: "og:image"),
            metaContent(in: head, property: "twitter:image"),
            metaNameContent(in: head, name: "twitter:image"),
            metaNameContent(in: head, name: "twitter:image:src"),
        ]
        for raw in candidates.compactMap(\.self) {
            guard
                let url = URL(string: raw, relativeTo: page)?.absoluteURL,
                let scheme = url.scheme?.lowercased(),
                scheme == "https" || scheme == "http"
            else { continue }
            return url
        }
        return nil
    }

    /// favicon 声明：第一个 rel 含 icon 的 `<link>` 的 href；
    /// 未声明不算失败——调用方回退 /favicon.ico（BR2.5 第二个 GET 仍然发出）。
    static func faviconLink(in head: String) -> String? {
        var searchStart = head.startIndex
        while let linkOpen = head.range(
            of: "<link", options: [.caseInsensitive], range: searchStart ..< head.endIndex
        ) {
            guard let tagClose = head.range(
                of: ">", range: linkOpen.upperBound ..< head.endIndex
            ) else { return nil }
            let tag = String(head[linkOpen.lowerBound ..< tagClose.upperBound])
            if let href = iconHref(inTag: tag) {
                return href
            }
            searchStart = tagClose.upperBound
        }
        return nil
    }

    /// rel 含 icon 的 link 才算 favicon 声明；单独抽出保持调用点可单行判读。
    private static func iconHref(inTag tag: String) -> String? {
        guard
            let rel = attributeValue(named: "rel", in: tag),
            rel.lowercased().contains("icon")
        else { return nil }
        return attributeValue(named: "href", in: tag)
    }

    // MARK: 私有

    /// 从命中点向两侧扩展出完整的 `<...>` 标签子串。
    private static func enclosingTag(around hit: Range<String.Index>, in source: String) -> String? {
        guard
            let open = source.range(
                of: "<", options: [.backwards], range: source.startIndex ..< hit.lowerBound
            ),
            let close = source.range(of: ">", range: hit.upperBound ..< source.endIndex)
        else { return nil }
        return String(source[open.lowerBound ..< close.upperBound])
    }

    private static func attributeValue(named name: String, in tag: String) -> String? {
        for quote in ["\"", "'"] {
            let needle = "\(name)=\(quote)"
            guard let hit = tag.range(of: needle, options: [.caseInsensitive]),
                  let end = tag.range(of: quote, range: hit.upperBound ..< tag.endIndex)
            else { continue }
            let raw = String(tag[hit.upperBound ..< end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return raw.isEmpty ? nil : unescape(raw)
        }
        return nil
    }

    /// 只解五个高频实体：完整实体表对「拿三个声明」是过度设计。
    private static func unescape(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }
}
