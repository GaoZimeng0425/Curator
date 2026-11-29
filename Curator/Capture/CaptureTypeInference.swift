import Foundation

// MARK: - 类型识别纯函数（BR2.1 / W3）

/// 收录类型启发式：enum 命名空间 + static，零 IO 零状态——
/// 识别跑在面板每次输入路径上，任何等待都会顶掉 NFR2 的交互预算。
enum CaptureTypeInference {
    /// 视频域名清单是设计决策而非穷举：主站 + 短链域各一条；
    /// 清单外站点宁可保守归 article 也不猜视频（用户可改，AC1.1.2）。
    nonisolated static let videoLinkHosts: Set<String> = [
        "youtube.com",
        "youtu.be",
        "bilibili.com",
        "b23.tv",
        "vimeo.com",
    ]

    /// 为什么 nonisolated：纯字符串/URL 判定不碰任何 actor 状态，
    /// 与 URLNormalizer 同理——供任意隔离域同步调用（沿 U1 纯函数约定）。
    nonisolated static func infer(_ payload: CapturePayload) -> ItemType {
        // 调用方已知类型直传（扩展识别结果），启发式不做二次猜测
        if let suggestedType = payload.suggestedType {
            return suggestedType
        }
        switch payload.source {
        case .url:
            let link = payload.value
            if matchesVideoHost(link) {
                return .videoLink
            }
            // GitHub 仓库与 Product Hunt 产品页归「产品」——库里存量就是这样（2026-11-27 实测
            // GitHub 634/656、PH 543/549 条是 product），同种条目同一种类型
            if isGitHubRepoPage(link) || isProductHuntProductPage(link) {
                return .product
            }
            return .article
        case .imageData:
            return .designImage
        case .name:
            return .techStack
        }
    }

    /// github.com/features/actions 这类导航路径的首段（小写），与抓取器里的 GitHubRepoDetection 同一张清单
    private nonisolated static let githubNonRepoFirstSegments: Set<String> = [
        "about", "apps", "business", "codespaces", "collections", "enterprise", "events",
        "explore", "features", "gist", "issues", "login", "marketplace", "new", "nonprofit",
        "notifications", "open-source", "orgs", "pricing", "pulls", "readme", "security",
        "settings", "sponsors", "signup", "site", "sso", "topics", "watch",
    ]

    /// GitHub 仓库页（/owner/repo 及其下的页面）；个人页、功能页不算。
    /// GitHubRepoDetection 住在依赖 Pulse 的抓取器文件里，进不了分享扩展，而本文件两边都编——各写一份精简版。
    private nonisolated static func isGitHubRepoPage(_ raw: String) -> Bool {
        guard
            let url = URL(string: raw),
            let host = url.host?.lowercased(),
            host == "github.com" || host == "www.github.com"
        else { return false }
        let segments = url.path.split(separator: "/").map { $0.lowercased() }
        guard segments.count >= 2 else { return false }
        return !githubNonRepoFirstSegments.contains(segments[0]) && segments.allSatisfy { !$0.isEmpty }
    }

    /// Product Hunt 的产品页（/products/… 与 /posts/…）；榜单首页、话题页不是单个产品，仍归文章。
    /// 与 MetadataFetcher.isProductHuntPage 同口径——那个文件依赖 Pulse，进不了分享扩展，这里各写一份。
    private nonisolated static func isProductHuntProductPage(_ raw: String) -> Bool {
        guard
            let url = URL(string: raw),
            let host = url.host?.lowercased(),
            host == "producthunt.com" || host.hasSuffix(".producthunt.com")
        else { return false }
        let path = url.path.lowercased()
        return path.hasPrefix("/products/") || path.hasPrefix("/posts/")
    }

    /// 域名命中判「本域或任意子域」：www. 前缀与移动端子域（m.youtube.com）
    /// 都是同一站点，逐字符相等会把最常见的粘贴形态漏判成 article。
    private nonisolated static func matchesVideoHost(_ raw: String) -> Bool {
        guard let host = URL(string: raw)?.host?.lowercased() else { return false }
        return videoLinkHosts.contains { domain in
            host == domain || host.hasSuffix(".\(domain)")
        }
    }
}
