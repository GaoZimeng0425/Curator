@testable import Curator
import XCTest

// MARK: - GitHub 星标客户端（分页 / 解码 / 错误归类 / 取令牌；传输层回放桩）

//
// 返回形状一律取自真实数据（2026-12-02 实测：GraphQL viewer.starredRepositories，408 个星标共 5 页），
// 样本在 Fixtures/GitHubStars/ 下：stars-page-1 是真实的第 1 页只留前 3 条边（节点、游标、totalCount 原样）；
// stars-page-last 是真实的最后一页原样（8 条、hasNextPage=false）；stars-page-sparse 把真实返回里
// description 为 null、primaryLanguage 为 null 的各一条装进真实的信封；两个 error 是实测抓到的响应体。
// 限流的 errors 形状取自 GitHub 文档，没实测过（用例里注明了）。样本不许手编——2026-11-28 的教训。
// 取令牌那条路用临时目录里的小脚本顶替 gh：不碰真实的登录态，也不出网。

/// 夹具目录 CuratorTests/BatchImport/Fixtures/GitHubStars/：按本文件的位置找，不依赖工作目录
enum GitHubStarsFixtures {
    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "Fixtures/GitHubStars/\(name).json"))
    }
}

/// 传输层回放桩：按游标回放（没有游标 = 第一页）；没登记的直接抛，顺带证明「多翻了一页不该翻的页」
@MainActor
final class GitHubTransportStub: GitHubTransport {
    var replies: [String: Data] = [:]
    var requestedCursors: [String?] = []
    var tokens: [String] = []

    func register(_ data: Data, forCursor cursor: String? = nil) {
        replies[cursor ?? "first"] = data
    }

    func graphql(_ query: String, variables: [String: String], token: String) async throws -> Data {
        let cursor = variables["cursor"]
        requestedCursors.append(cursor)
        tokens.append(token)
        guard let body = replies[cursor ?? "first"] else {
            throw GitHubStarsError.api(message: "桩没登记这一页")
        }
        return body
    }
}

@MainActor
final class GitHubStarsClientTests: XCTestCase {
    /// stars-page-1 末尾给的真实游标（指向第 1 页最后一条）
    private let pageOneCursor = "Y3Vyc29yOnYyOpK5MjAyNS0xMi0yMVQxMToyMTozNSswODowMM4mZyax"

    /// 限流时的 errors（形状取自 GitHub 文档，没实测过）
    private let rateLimitedBody = #"{"data":null,"errors":[{"type":"RATE_LIMITED","message":"Something went wrong while executing your query. Please include … when you contact us."}]}"#

    // MARK: 分页

    /// 按游标翻到没有下一页为止；令牌只问一次，每页请求都带着
    func testFollowsTheCursorUntilTheLastPage() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("stars-page-1"))
        try stub.register(GitHubStarsFixtures.data("stars-page-last"), forCursor: pageOneCursor)

        let repos = try await GitHubStarsClient(transport: stub, tokenProvider: { "stub-token" }).starredRepositories()

        XCTAssertEqual(stub.requestedCursors, [nil, pageOneCursor], "第一页不带游标，之后用上一页给的游标")
        XCTAssertEqual(repos.count, 11, "3 + 8：两页接起来")
        XCTAssertEqual(repos.first?.nameWithOwner, "stablebox/StableBar", "最近星标的在前（接口按星标时间倒序）")
        XCTAssertEqual(repos.last?.nameWithOwner, "nodejs/node")
        XCTAssertEqual(Set(stub.tokens), ["stub-token"], "令牌只问一次，每页请求都带着")
    }

    func testStopsWhenThereIsNoNextPage() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("stars-page-last"))

        let repos = try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories()

        XCTAssertEqual(repos.count, 8)
        XCTAssertEqual(stub.requestedCursors, [nil], "hasNextPage 为假就不再翻")
    }

    /// 同一个仓库只留一条；游标不再前进（下一页还是同一个游标）也停下来
    func testRepeatedRepositoryIsListedOnce() async throws {
        let stub = GitHubTransportStub()
        let page = try GitHubStarsFixtures.data("stars-page-1")
        stub.register(page)
        stub.register(page, forCursor: pageOneCursor)

        let repos = try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories()

        XCTAssertEqual(repos.map(\.nameWithOwner), ["stablebox/StableBar", "volcengine/OpenViking", "CopilotKit/OpenBot"])
        XCTAssertEqual(stub.requestedCursors.count, 2, "第二页给的游标与它自己的一样，不再翻")
    }

    // MARK: 解码

    func testDecodesRepositoryFields() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("stars-page-last"))

        let repos = try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories()

        let repo = try XCTUnwrap(repos.first)
        XCTAssertEqual(repo.nameWithOwner, "ustbhuangyi/better-scroll")
        XCTAssertEqual(repo.description, ":scroll: inspired by iscroll, and it supports more features and has a better scroll perfermance")
        XCTAssertEqual(repo.url, "https://github.com/ustbhuangyi/better-scroll")
        XCTAssertEqual(repo.stargazerCount, 16423)
        XCTAssertEqual(repo.primaryLanguage?.name, "TypeScript")
        XCTAssertEqual(repo.owner.login, "ustbhuangyi")
        XCTAssertEqual(
            repo.openGraphImageUrl,
            "https://opengraph.githubassets.com/e000f9cc600de5fe1bdbc3f003599a9aed4923ff4f8bc36f2439ad39c1002e06/ustbhuangyi/better-scroll"
        )
    }

    /// 真实返回里 description / primaryLanguage 都可以是 null（没有简介的空仓库、纯文档仓库）
    func testMissingDescriptionAndLanguageDecodeAsNil() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("stars-page-sparse"))

        let repos = try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories()

        XCTAssertEqual(repos.map(\.nameWithOwner), ["GaoZimeng0425/DynamicIsland", "CashewTeam/awesome-smartisanOS"])
        let withoutDescription = try XCTUnwrap(repos.first)
        let withoutLanguage = try XCTUnwrap(repos.last)
        XCTAssertNil(withoutDescription.description)
        XCTAssertEqual(withoutDescription.primaryLanguage?.name, "Kotlin")
        XCTAssertNil(withoutLanguage.primaryLanguage)
        XCTAssertNotNil(withoutLanguage.description)
    }

    // MARK: 错误

    /// 查询出错仍是 HTTP 200，说明在 errors 里
    func testGraphQLErrorsAreReported() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("error-unknown-field"))

        await assertThrows(
            try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories(),
            equals: .api(message: "Field 'noSuchField' doesn't exist on type 'User'")
        )
    }

    func testRateLimitedErrorsAreSeparated() async {
        let stub = GitHubTransportStub()
        stub.register(Data(rateLimitedBody.utf8))

        do {
            _ = try await GitHubStarsClient(transport: stub, tokenProvider: { "t" }).starredRepositories()
            XCTFail("应当抛 rateLimited")
        } catch let GitHubStarsError.rateLimited(message) {
            XCTAssertTrue(message.contains("Something went wrong"), "接口给的说明原样带上")
        } catch {
            XCTFail("应当抛 rateLimited，实际 \(error)")
        }
    }

    func testUnexpectedShapeIsMalformed() async throws {
        let notJson = GitHubTransportStub()
        notJson.register(Data("{".utf8))
        await assertThrows(
            try await GitHubStarsClient(transport: notJson, tokenProvider: { "t" }).starredRepositories(),
            equals: .malformed
        )

        // 既没有 data 也没有 errors：同样算形状不对
        let empty = GitHubTransportStub()
        empty.register(Data("{}".utf8))
        await assertThrows(
            try await GitHubStarsClient(transport: empty, tokenProvider: { "t" }).starredRepositories(),
            equals: .malformed
        )
    }

    /// 没拿到令牌就不出网：原样的错误上抛，一页都不请求
    func testTokenFailureStopsBeforeAnyRequest() async throws {
        let stub = GitHubTransportStub()
        try stub.register(GitHubStarsFixtures.data("stars-page-last"))
        let signedOut = GitHubStarsError.notLoggedIn("还没有登录 GitHub")
        let client = GitHubStarsClient(transport: stub, tokenProvider: { throw signedOut })

        await assertThrows(try await client.starredRepositories(), equals: signedOut)
        XCTAssertTrue(stub.requestedCursors.isEmpty, "没登录就不该出网")
    }

    // MARK: 状态码归类（GitHubSession.classify）

    func testUnauthorizedIsNotLoggedIn() throws {
        let failure = try GitHubSession.classify(status: 401, body: GitHubStarsFixtures.data("error-unauthorized"))

        guard case let .notLoggedIn(hint) = failure else {
            return XCTFail("401 应当归成没登录，实际 \(String(describing: failure))")
        }
        XCTAssertTrue(hint.contains("gh auth login"), "没登录的原因里要带下一步该做什么")
    }

    func testRateLimitedStatusIsSeparated() {
        let failure = GitHubSession.classify(status: 403, body: Data(rateLimitedBody.utf8))

        guard case .rateLimited = failure else {
            return XCTFail("限流应单列（界面要说稍后再试），实际 \(String(describing: failure))")
        }
    }

    func testOtherFailureCarriesTheMessage() throws {
        let body = try GitHubStarsFixtures.data("error-unauthorized")

        XCTAssertEqual(GitHubSession.classify(status: 200, body: body), nil, "2xx 不是错误")
        XCTAssertEqual(
            GitHubSession.classify(status: 500, body: body),
            .api(message: "Bad credentials"),
            "其余状态码带上接口给的说明（这里借 401 的响应体，只看说明是否读出来）"
        )
        XCTAssertEqual(GitHubSession.classify(status: 502, body: Data("<html>".utf8)), .api(message: "HTTP 502"), "响应体不是 JSON 时给状态码")
    }

    // MARK: 取令牌（gh auth token）

    /// 在临时目录里写一个顶替 gh 的小脚本（可执行），测试完整个目录删掉
    private func makeFakeGH(_ script: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-github-cli-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "gh")
        try Data(("#!/bin/sh\n" + script + "\n").utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// 标准输出就是令牌；首尾空白去掉
    func testAuthTokenIsReadFromTheCommandOutput() async throws {
        let gh = try makeFakeGH(#"printf '%s\n' '  fake-token  '"#)

        let token = try await GitHubStarsCLI.authToken(at: gh)

        XCTAssertEqual(token, "fake-token")
    }

    /// 退出码非零 = 没登录，原因里带下一步
    func testFailedCommandMeansNotLoggedIn() async throws {
        let gh = try makeFakeGH("echo 'error: no OAuth token found' >&2; exit 1")

        await assertNotLoggedIn { try await GitHubStarsCLI.authToken(at: gh) }
    }

    /// 退出码为 0 但什么都没打印：同样不算登录
    func testEmptyOutputMeansNotLoggedIn() async throws {
        let gh = try makeFakeGH("exit 0")

        await assertNotLoggedIn { try await GitHubStarsCLI.authToken(at: gh) }
    }

    func testGhIsLookedUpInTheSearchPath() throws {
        let gh = try makeFakeGH("true")

        XCTAssertEqual(GitHubStarsCLI.ghInSearchPath("/usr/bin:\(gh.deletingLastPathComponent().path)"), gh.path)
        XCTAssertNil(GitHubStarsCLI.ghInSearchPath("/usr/bin:/bin"), "PATH 里没有就是没有")
        XCTAssertNil(GitHubStarsCLI.ghInSearchPath(""), "PATH 为空")
    }

    // MARK: 辅助

    private func assertThrows(
        _ expression: @autoclosure () async throws -> some Any,
        equals expected: GitHubStarsError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await expression()
            XCTFail("应当抛 \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? GitHubStarsError, expected, file: file, line: line)
        }
    }

    private func assertNotLoggedIn(
        _ expression: () async throws -> String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            let token = try await expression()
            XCTFail("应当抛 notLoggedIn，实际拿到了 \(token.count) 个字符", file: file, line: line)
        } catch let GitHubStarsError.notLoggedIn(hint) {
            XCTAssertTrue(hint.contains("gh auth login"), "没登录的原因里要带下一步该做什么", file: file, line: line)
        } catch {
            XCTFail("应当抛 notLoggedIn，实际 \(error)", file: file, line: line)
        }
    }
}
