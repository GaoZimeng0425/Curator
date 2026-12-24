@testable import Curator
import XCTest

// MARK: - GitHub 仓库接口客户端（查账号 / 查 / 建私有仓库；传输层回放桩）

//
// 样本在 Fixtures/GitHubSync/，2026-12-07 用 gh api 抓的真实返回，只留客户端解码的字段、值原样：
// user = GET /user；repo-private / repo-public = 一个私有、一个公开的仓库；repo-not-found = 404 的返回体；
// unauthorized = 带无效令牌请求时的 401 返回体。
// 建仓库（POST /user/repos）的返回没有实测——不在用户账号上真建一个仓库当样本；它的返回体按 GitHub 文档
// 与 GET /repos 是同一个仓库对象，用例里拿 repo-private 当返回体，只断言请求本身与解码。

/// 夹具目录 CuratorTests/GitHubSync/Fixtures/：按本文件的位置找，不依赖工作目录
enum GitHubSyncFixtures {
    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "Fixtures/\(name).json"))
    }
}

/// REST 传输桩：按次序回放（状态码 + 响应体），记下每个请求；没登记的直接抛，顺带证明「多问了一个不该问的」
@MainActor
final class GitHubRESTTransportStub: GitHubRESTTransport {
    var replies: [(status: Int, body: Data)] = []
    private(set) var requests: [GitHubRESTRequest] = []
    private(set) var tokens: [String] = []

    func send(_ request: GitHubRESTRequest, token: String) async throws -> (status: Int, body: Data) {
        requests.append(request)
        tokens.append(token)
        guard !replies.isEmpty else {
            throw GitHubStarsError.network("桩没登记这个请求：\(request.method) \(request.path)")
        }
        return replies.removeFirst()
    }
}

@MainActor
final class GitHubRepoClientTests: XCTestCase {
    private let stub = GitHubRESTTransportStub()

    private var client: GitHubRepoClient {
        GitHubRepoClient(transport: stub)
    }

    // MARK: 账号

    func testUserDecodesTheLoginAndID() async throws {
        stub.replies = try [(200, GitHubSyncFixtures.data("user"))]

        let user = try await client.user(token: "stub-token")

        XCTAssertEqual(user, GitHubRepoClient.User(login: "GaoZimeng0425", id: 16_776_282))
        XCTAssertEqual(stub.requests, [GitHubRESTRequest(path: "user")])
        XCTAssertEqual(stub.tokens, ["stub-token"], "令牌只进请求，用例里是假的")
    }

    // MARK: 查仓库

    func testRepositoryDecodesTheBranchAndItsVisibility() async throws {
        stub.replies = try [(200, GitHubSyncFixtures.data("repo-private"))]

        let repository = try await client.repository(owner: "GaoZimeng0425", name: "herdr-orchestrate", token: "stub-token")

        XCTAssertEqual(repository, GitHubRepoClient.Repository(fullName: "GaoZimeng0425/herdr-orchestrate", defaultBranch: "main", isPrivate: true))
        XCTAssertEqual(stub.requests, [GitHubRESTRequest(path: "repos/GaoZimeng0425/herdr-orchestrate")])
    }

    /// 404 不是失败：名下没有同名仓库，调用方去建
    func testRepositoryIsNilWhenItDoesNotExist() async throws {
        stub.replies = try [(404, GitHubSyncFixtures.data("repo-not-found"))]

        let repository = try await client.repository(owner: "GaoZimeng0425", name: "curator-library", token: "stub-token")

        XCTAssertNil(repository)
    }

    // MARK: 建仓库

    func testCreateAsksForAPrivateEmptyRepositoryUnderThatName() async throws {
        stub.replies = try [(201, GitHubSyncFixtures.data("repo-private"))]

        let created = try await client.createPrivateRepository(named: "curator-library", token: "stub-token")

        let request = try XCTUnwrap(stub.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "user/repos")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.body)) as? [String: Any])
        XCTAssertEqual(body["name"] as? String, "curator-library")
        XCTAssertEqual(body["private"] as? Bool, true, "必须是私有：库里是用户的个人收藏")
        XCTAssertEqual(body["auto_init"] as? Bool, false, "不放 README：第一个提交由 Curator 推")
        XCTAssertEqual(created.fullName, "GaoZimeng0425/herdr-orchestrate", "返回体与查仓库是同一个形状")
    }

    // MARK: 失败

    func testAnExpiredTokenBecomesNotLoggedIn() async throws {
        stub.replies = try [(401, GitHubSyncFixtures.data("unauthorized"))]

        do {
            _ = try await client.user(token: "expired")
            XCTFail("令牌失效应当抛")
        } catch let error as GitHubStarsError {
            XCTAssertEqual(error, .notLoggedIn("GitHub 登录已失效：在终端重新运行 gh auth login"))
        }
    }

    /// 其余失败带接口自己给的说明（样本是真实的 404 返回体，这里配 403 当「别的失败」用）
    func testOtherFailuresCarryWhatGitHubSaid() async throws {
        stub.replies = try [(403, GitHubSyncFixtures.data("repo-not-found"))]

        do {
            _ = try await client.user(token: "stub-token")
            XCTFail("403 应当抛")
        } catch let error as GitHubStarsError {
            XCTAssertEqual(error, .api(message: "Not Found"))
        }
    }

    func testABodyOfTheWrongShapeIsReportedAsMalformed() async throws {
        stub.replies = [(200, Data("{\"unexpected\": true}".utf8))]

        do {
            _ = try await client.user(token: "stub-token")
            XCTFail("形状不对应当抛")
        } catch let error as GitHubMirrorError {
            XCTAssertEqual(error, .malformedResponse)
        }
    }
}
