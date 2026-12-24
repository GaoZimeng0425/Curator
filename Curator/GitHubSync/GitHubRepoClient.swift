import Foundation
import os

// MARK: - GitHub 仓库接口（首次打开同步开关时用：查账号、查 / 建私有仓库）

//
// 2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」。打开开关时要先知道三件事：登录的是谁
// （建在哪个账号名下、提交署名用谁）、名下有没有同名的仓库（有就沿用，没有就建一个私有的）、
// 仓库的默认分支叫什么（本地分支跟它同名，推上去才是默认分支）。
// 与 GitHubStarsClient 同一手法：传输是端口（GitHubRESTTransport），这里一个请求都不出网——
// 形状与状态码的分流都用真实返回回放（GitHubRepoClientTests，样本在 Fixtures/GitHubSync/）。

/// REST 传输端口：回原始状态码与响应体——「仓库不存在」是 404，得由调用方分流，不能一律当失败。
/// 生产 = GitHubSession；单测注入桩
protocol GitHubRESTTransport: Sendable {
    func send(_ request: GitHubRESTRequest, token: String) async throws -> (status: Int, body: Data)
}

nonisolated struct GitHubRESTRequest: Equatable, Sendable {
    var method: String
    /// 相对 https://api.github.com 的路径
    var path: String
    var body: Data?

    init(method: String = "GET", path: String, body: Data? = nil) {
        self.method = method
        self.path = path
        self.body = body
    }
}

@MainActor
final class GitHubRepoClient {
    /// REST 的根；GraphQL 是另一个地址（GitHubStarsClient.endpoint）
    nonisolated static let baseURL = URL(string: "https://api.github.com/")!

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Curator", category: "github")

    private let transport: any GitHubRESTTransport

    init(transport: any GitHubRESTTransport) {
        self.transport = transport
    }

    /// 令牌对应的是哪个账号（只要 login 与 id；id 用来拼提交署名的 noreply 邮箱）
    func user(token: String) async throws -> User {
        let response = try await transport.send(GitHubRESTRequest(path: "user"), token: token)
        try Self.check(response)
        return try decode(User.self, from: response.body)
    }

    /// 这个账号名下的仓库；不存在（404）= nil
    func repository(owner: String, name: String, token: String) async throws -> Repository? {
        let response = try await transport.send(GitHubRESTRequest(path: "repos/\(owner)/\(name)"), token: token)
        if response.status == 404 {
            return nil
        }
        try Self.check(response)
        return try decode(Repository.self, from: response.body)
    }

    /// 建一个私有的空仓库（不放 README：第一个提交由 Curator 推上去）
    func createPrivateRepository(named name: String, token: String) async throws -> Repository {
        let body = try JSONSerialization.data(withJSONObject: [
            "name": name,
            "private": true,
            "auto_init": false,
            "description": GitHubMirror.repositoryDescription,
        ])
        let response = try await transport.send(GitHubRESTRequest(method: "POST", path: "user/repos", body: body), token: token)
        try Self.check(response)
        return try decode(Repository.self, from: response.body)
    }

    // MARK: 类型

    nonisolated struct User: Decodable, Equatable, Sendable {
        let login: String
        let id: Int

        enum CodingKeys: String, CodingKey {
            case login
            case id
        }
    }

    /// 仓库对象里同步用得到的三项；建仓库的返回体也是同一个形状
    nonisolated struct Repository: Decodable, Equatable, Sendable {
        let fullName: String
        let defaultBranch: String
        let isPrivate: Bool

        enum CodingKeys: String, CodingKey {
            case fullName = "full_name"
            case defaultBranch = "default_branch"
            case isPrivate = "private"
        }
    }

    // MARK: 内部

    /// 2xx 以外按 GitHubSession 同一套归类（401 = 登录失效，其余带接口给的说明）
    nonisolated static func check(_ response: (status: Int, body: Data)) throws {
        if let failure = GitHubSession.classify(status: response.status, body: response.body) {
            throw failure
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from body: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            // 只记解码错误与字节数，不记返回内容
            Self.log.error("GitHub 接口的返回不是预期形状（\(body.count) 字节）：\(String(describing: error), privacy: .public)")
            throw GitHubMirrorError.malformedResponse
        }
    }
}
