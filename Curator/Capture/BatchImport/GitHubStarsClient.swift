import Foundation
import os

// MARK: - GitHub 星标客户端（GraphQL 分页 + 解码；传输层与令牌来源都注入）

//
// 2026-12-02 用户：「加一个需求, github 星标, 我 github 上有很多我 star 的项目, 也要列出来」。
// 与 BilibiliClient 同一手法：传输层是端口（生产 = GitHubSession，单测注入回放桩），
// 分页与解码逻辑必须能脱离网络验证——这里一个请求都不出网。

/// 传输端口：发一条 GraphQL 查询，回原始响应体。令牌只进请求头，不进日志；
/// 状态码与网络错误在这一层归类成 GitHubStarsError 上抛
protocol GitHubTransport {
    func graphql(_ query: String, variables: [String: String], token: String) async throws -> Data
}

@MainActor
final class GitHubStarsClient {
    static let endpoint = URL(string: "https://api.github.com/graphql")!
    static let pageSize = 100
    /// 分页硬顶（一万个星标）：只防游标不前进时停不下来
    static let maxPages = 100

    /// 与 GitHub 星标页默认的「Recently starred」同序：最近星标的在前。
    /// 节点类型是接口 Starrable，取仓库字段要写 `... on Repository`
    static let starredQuery = """
    query($cursor: String) {
      viewer {
        login
        starredRepositories(first: \(pageSize), after: $cursor, orderBy: {field: STARRED_AT, direction: DESC}) {
          totalCount
          pageInfo { hasNextPage endCursor }
          edges {
            starredAt
            node {
              ... on Repository {
                nameWithOwner
                description
                url
                stargazerCount
                openGraphImageUrl
                primaryLanguage { name }
                owner { login }
              }
            }
          }
        }
      }
    }
    """

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Curator", category: "github")

    private let transport: any GitHubTransport
    private let tokenProvider: () async throws -> String

    init(transport: any GitHubTransport, tokenProvider: @escaping () async throws -> String) {
        self.transport = transport
        self.tokenProvider = tokenProvider
    }

    /// 全部星标，最近星标的在前。令牌只问一次（没登录在这一步就抛），再按游标翻到没有下一页
    func starredRepositories() async throws -> [GitHubStarredRepo] {
        let token = try await tokenProvider()
        var repos: [GitHubStarredRepo] = []
        var seen = Set<String>()
        var cursor: String?
        for _ in 1 ... Self.maxPages {
            let data = try await transport.graphql(
                Self.starredQuery,
                variables: cursor.map { ["cursor": $0] } ?? [:],
                token: token
            )
            let connection = try decoded(data)
            // 同一个仓库只留一条（翻页期间新星标一个会把后面的页顶出重复）
            for edge in connection.edges {
                guard let repo = edge.node, seen.insert(repo.nameWithOwner.lowercased()).inserted else { continue }
                repos.append(repo)
            }
            guard connection.pageInfo.hasNextPage, let next = connection.pageInfo.endCursor, next != cursor else { break }
            cursor = next
        }
        return repos
    }

    // MARK: 内部

    /// 拆信封：出错的查询仍是 HTTP 200、errors 里有说明——归类上抛；data 缺席算形状不对
    private func decoded(_ data: Data) throws -> GitHubStarsPage.Connection {
        let page: GitHubStarsPage
        do {
            page = try JSONDecoder().decode(GitHubStarsPage.self, from: data)
        } catch {
            // 只记解码错误（它说明了缺哪个键）和字节数，不记返回内容——那是用户的星标清单
            Self.log.error("GitHub 接口的返回不是预期形状（\(data.count) 字节）：\(String(describing: error), privacy: .public)")
            throw GitHubStarsError.malformed
        }
        if let errors = page.errors, !errors.isEmpty {
            throw GitHubStarsError.classify(errors: errors)
        }
        guard let connection = page.data?.viewer.starredRepositories else { throw GitHubStarsError.malformed }
        return connection
    }
}
