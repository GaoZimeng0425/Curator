@testable import Curator
import XCTest

// MARK: - git 命令面：真 /usr/bin/git 在临时目录里跑

//
// 配置里带署名、关掉全局与系统配置——结果不随机器变（本机有没有配 gpgsign / 钩子都一样）。

final class GitClientTests: XCTestCase {
    private var directory: URL!
    private var git: GitClient!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-git-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var configuration = GitConfiguration()
        configuration.configArguments += ["user.name=Curator Test", "user.email=curator@test.invalid"]
        configuration.environment.merge(["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]) { _, override in override }
        git = GitClient(root: directory, configuration: configuration)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testPlainDirectoryIsNotARepository() async throws {
        let state = try await git.inspect()
        XCTAssertFalse(state.isRepository)
        XCTAssertNil(state.currentBranch)
        XCTAssertNil(state.remoteURL)
    }

    func testInitializeStageAndInspect() async throws {
        try await git.initialize(branch: "main")
        try "hello".write(to: directory.appending(path: "a.md"), atomically: true, encoding: .utf8)
        var state = try await git.inspect()
        XCTAssertTrue(state.isRepository)
        XCTAssertEqual(state.currentBranch, "main")
        XCTAssertEqual(state.dirtyPathCount, 1)

        let committed = try await git.stageAllAndCommit(message: "首次")
        XCTAssertTrue(committed)
        state = try await git.inspect()
        XCTAssertEqual(state.dirtyPathCount, 0)
        let head = try await git.headCommit()
        XCTAssertNotNil(head)

        let again = try await git.stageAllAndCommit(message: "空")
        XCTAssertFalse(again, "没有改动就不提交")
    }

    /// 只是游离 HEAD（手工 checkout 了某个提交），不是变基做到一半：如实报「没有变基进行中」
    func testDetachedHeadWithoutRebaseIsNotInProgress() async throws {
        try await git.initialize(branch: "main")
        try "hello".write(to: directory.appending(path: "a.md"), atomically: true, encoding: .utf8)
        _ = try await git.stageAllAndCommit(message: "首次")
        let checkout = try await git.run(["checkout", "--quiet", "--detach"])
        XCTAssertTrue(checkout.isSuccess, checkout.failureDescription)

        let state = try await git.inspect()

        XCTAssertNil(state.currentBranch)
        XCTAssertFalse(state.isRebaseInProgress)
    }

    func testUnbornBranchHasNoHead() async throws {
        try await git.initialize(branch: "main")
        let head = try await git.headCommit()
        XCTAssertNil(head)
    }

    func testConfigValueIsNilWhenUnset() async throws {
        try await git.initialize(branch: "main")
        let value = try await git.configValue("user.signingkey")
        XCTAssertNil(value)
    }

    /// 中文路径原样输出（core.quotePath=false）：冲突文件列表要能原样显示给用户。
    /// 整个目录都是新的时，status 把它折叠成一条（目录名加斜杠），不逐个列文件
    func testChinesePathsAreNotQuoted() async throws {
        try await git.initialize(branch: "main")
        try FileManager.default.createDirectory(
            at: directory.appending(path: "应用/macOS", directoryHint: .isDirectory),
            withIntermediateDirectories: true
        )
        try "x".write(to: directory.appending(path: "应用/macOS/条目.md"), atomically: true, encoding: .utf8)
        let paths = try await git.dirtyPaths()
        XCTAssertEqual(paths, ["?? 应用/"])
    }
}
