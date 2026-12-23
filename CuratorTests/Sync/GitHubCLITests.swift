@testable import Curator
import XCTest

// MARK: - gh 命令面与仓库名：gh 换成一个假脚本，不联网、不看登录

final class GitHubCLITests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-gh-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// 写一个可执行的假 gh
    private func writeFakeGH(_ script: String) throws -> String {
        let path = directory.appending(path: "gh")
        try script.write(to: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)
        return path.path
    }

    func testLocateFindsExecutableInGivenDirectories() throws {
        XCTAssertNil(GitHubCLI.locate(in: ["/nonexistent", directory.path]))
        let gh = try writeFakeGH("#!/bin/sh\nexit 0\n")
        XCTAssertEqual(GitHubCLI.locate(in: ["/nonexistent", directory.path]), gh)
        XCTAssertNil(GitHubCLI.locate(in: []), "没有可找的目录 = 找不到")
    }

    func testRepositoryNameIsNormalizedOrRejected() {
        XCTAssertEqual(GitHubRepoName.normalize("library", login: "me"), "me/library")
        XCTAssertEqual(GitHubRepoName.normalize("me/library", login: "me"), "me/library")
        XCTAssertEqual(GitHubRepoName.normalize(" https://github.com/me/library.git ", login: "me"), "me/library")
        XCTAssertEqual(GitHubRepoName.normalize("git@github.com:me/library.git", login: "me"), "me/library")
        XCTAssertNil(GitHubRepoName.normalize("", login: "me"))
        XCTAssertNil(GitHubRepoName.normalize("a/b/c", login: "me"))
        XCTAssertNil(GitHubRepoName.normalize("me/lib rary", login: "me"))
        XCTAssertNil(GitHubRepoName.normalize("me/../etc", login: "me"))
        XCTAssertEqual(GitHubRepoName.fromRemoteURL("https://github.com/me/library.git"), "me/library")
        XCTAssertEqual(GitHubRepoName.fromRemoteURL("git@github.com:me/library.git"), "me/library")
        XCTAssertNil(GitHubRepoName.fromRemoteURL("/Users/me/origin.git"), "本地的裸仓库不是 GitHub")
        XCTAssertEqual(GitHubRepoName.httpsRemoteURL(for: "me/library"), "https://github.com/me/library.git")
        XCTAssertEqual(GitHubRepoName.webURL(for: "me/library")?.absoluteString, "https://github.com/me/library")
    }

    func testRepositoryIsParsedAndMissingRepositoryIsNil() async throws {
        let script = try writeFakeGH("""
        #!/bin/sh
        case "$3" in
          me/there) echo '{"defaultBranchRef":{"name":"main"},"nameWithOwner":"me/there"}' ;;
          me/empty) echo '{"defaultBranchRef":null,"nameWithOwner":"me/empty"}' ;;
          *) echo "Could not resolve to a Repository" 1>&2; exit 1 ;;
        esac
        """)
        let cli = GitHubCLI(executable: script)

        let there = try await cli.repository(named: "me/there")
        XCTAssertEqual(there, GitHubRepository(nameWithOwner: "me/there", defaultBranch: "main"))
        let empty = try await cli.repository(named: "me/empty")
        XCTAssertEqual(
            empty,
            GitHubRepository(nameWithOwner: "me/empty", defaultBranch: "main"),
            "空仓库没有默认分支，按 main"
        )
        let nowhere = try await cli.repository(named: "me/nowhere")
        XCTAssertNil(nowhere)
    }

    /// 连不上要与「没这个仓库」分开：前者抛错（界面说网络），后者回 nil（界面说名字或权限）
    func testNetworkTroubleIsReportedAsFailure() async throws {
        let script = try writeFakeGH("""
        #!/bin/sh
        echo "error connecting to api.github.com" 1>&2
        exit 1
        """)
        let cli = GitHubCLI(executable: script)
        do {
            _ = try await cli.repository(named: "me/there")
            XCTFail("连不上不该当成「找不到仓库」")
        } catch let error as GitHubClientError {
            XCTAssertEqual(error, .failed(detail: "error connecting to api.github.com"))
        }
    }

    func testLoginNameAndLoginStatusComeFromGh() async throws {
        let script = try writeFakeGH("""
        #!/bin/sh
        case "$1 $2" in
          "auth status") exit 0 ;;
          "api user") echo "$4" | sed 's/\\.login/me/; s/\\.id/12345/' ;;
        esac
        """)
        let cli = GitHubCLI(executable: script)
        let loggedIn = try await cli.isLoggedIn()
        XCTAssertTrue(loggedIn)
        let login = try await cli.loginName()
        XCTAssertEqual(login, "me")
        let id = try await cli.accountID()
        XCTAssertEqual(id, "12345")
    }
}
