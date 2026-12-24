import Foundation

// MARK: - GitHub 星标接口的形状与错误面（来源目录「GitHub」）

//
// 数据面 = GraphQL `viewer.starredRepositories`：按星标时间倒序、游标分页、一页 100 条。
// 选 GraphQL 不选 REST：仓库预览图（openGraphImageUrl）只有 GraphQL 给——REST 不带令牌也读得到公开的星标，
// 但卡片就没有图可用（2026-12-02 实测）。
// 形状一律取自真实返回（2026-12-02 实测：408 个星标、5 页；样本见 GitHubStarsClientTests）：
// description / primaryLanguage 都可为 null；查询出错时仍是 HTTP 200，`errors` 里带说明、`data` 缺席；
// 令牌不对是 HTTP 401，响应体是 REST 风格的 `{ message, documentation_url, status }`。

nonisolated enum GitHubStarsError: Error, Equatable {
    /// 本机没有可用的 GitHub 登录：没装 gh / gh 没登录 / 令牌失效——带该怎么办的一句话
    case notLoggedIn(String)
    /// 触发限流（界面要说「稍后再试」）
    case rateLimited(String)
    case api(message: String)
    /// 连不上 api.github.com / 响应不是 HTTP
    case network(String)
    /// 响应不是预期的 JSON 形状
    case malformed

    /// GraphQL 的 errors 数组归类：RATE_LIMITED 单列，其余把说明串起来
    nonisolated static func classify(errors: [GitHubStarsPage.GraphError]) -> GitHubStarsError {
        let message = errors.map(\.message).joined(separator: "；")
        if errors.contains(where: { $0.type == "RATE_LIMITED" }) {
            return .rateLimited(message)
        }
        return .api(message: message)
    }
}

/// 一页星标的返回：`data.viewer.starredRepositories`，出错时只有 `errors`
nonisolated struct GitHubStarsPage: Decodable {
    nonisolated struct Payload: Decodable {
        let viewer: Viewer
    }

    nonisolated struct Viewer: Decodable {
        let login: String
        let starredRepositories: Connection
    }

    nonisolated struct Connection: Decodable {
        let totalCount: Int
        let pageInfo: PageInfo
        let edges: [Edge]
    }

    nonisolated struct PageInfo: Decodable {
        let hasNextPage: Bool
        let endCursor: String?
    }

    nonisolated struct Edge: Decodable {
        let starredAt: String
        /// 节点类型是接口 Starrable：仓库已不可见时可以是 null，调用处跳过
        let node: GitHubStarredRepo?
    }

    nonisolated struct GraphError: Decodable {
        /// 如 RATE_LIMITED；字段查询写错的那种错误没有这个键，所以是可选
        let type: String?
        let message: String
    }

    let data: Payload?
    let errors: [GraphError]?
}

/// 一个星标了的仓库（GraphQL Repository 节点的最小投影，只取卡片与详情用得上的字段）
nonisolated struct GitHubStarredRepo: Decodable, Equatable, Sendable {
    nonisolated struct Language: Decodable, Equatable, Sendable {
        let name: String
    }

    nonisolated struct Owner: Decodable, Equatable, Sendable {
        let login: String
    }

    let nameWithOwner: String
    let description: String?
    let url: String
    let stargazerCount: Int
    /// 预览图：仓库自定义的社交卡；没自定义时是 GitHub 自动生成的（账号头像 + 仓库名 + 简介）
    let openGraphImageUrl: String?
    /// 纯文档仓库等可以没有主语言
    let primaryLanguage: Language?
    let owner: Owner
}

/// REST 风格的错误体（401 等）：`{ message, documentation_url, status }`
nonisolated struct GitHubMessageBody: Decodable {
    let message: String?
}
