@testable import Curator
import XCTest

// MARK: - 资料库的 git 仓库封装（临时目录里的真 git；不出网——推送推到本地裸仓库）

//
// 2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」。同步真正依赖的几条 git 行为，
// 都在这里用系统的 git 验：没有提交时也比较得出暂存区的差别、署名来自 -c 而不是用户的全局配置、
// 推得上去 / 被拒认得出、远程已有的历史能接上而库里的文件一个都不被改动。
// 凭据助手传 nil、origin 是本地裸仓库：不碰本机的 gh，也没有任何网络。

final class LibraryGitRepoTests: XCTestCase {
    private var scratch: URL!
    private var root: URL!
    private let author = LibraryGitRepo.Author(login: "someone", id: 1234)

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appending(path: "git-repo-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = scratch.appending(path: "library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: scratch)
    }

    // MARK: 命令怎么拼

    /// 署名、不签名、凭据助手都以 -c 传：不改用户的 git 配置；凭据助手先置空一条再挂 gh
    func testArgumentsCarryIdentityAndCredentialHelperWithoutTouchingUserConfig() {
        let gh = URL(fileURLWithPath: "/opt/homebrew/bin/gh")

        let arguments = LibraryGitRepo.arguments(
            root: root, author: author, credentialHelper: gh, command: ["push", "origin", "main"]
        )

        XCTAssertEqual(arguments, [
            "-C", root.path,
            "-c", "user.name=someone",
            "-c", "user.email=1234+someone@users.noreply.github.com",
            "-c", "commit.gpgsign=false",
            "-c", "credential.https://github.com.helper=",
            "-c", "credential.https://github.com.helper=!'/opt/homebrew/bin/gh' auth git-credential",
            "-c", "http.lowSpeedLimit=1024",
            "-c", "http.lowSpeedTime=60",
            "push", "origin", "main",
        ])
    }

    func testArgumentsWithoutAGhMentionNoCredentialsAtAll() {
        let arguments = LibraryGitRepo.arguments(root: root, author: author, credentialHelper: nil, command: ["add", "--all"])

        XCTAssertFalse(arguments.contains { $0.contains("credential") })
    }

    func testShellQuotedKeepsAPathInOnePieceEvenWithSpacesAndQuotes() {
        XCTAssertEqual(LibraryGitRepo.shellQuoted("/opt/homebrew/bin/gh"), "'/opt/homebrew/bin/gh'")
        XCTAssertEqual(LibraryGitRepo.shellQuoted("/Users/a b/bin/gh"), "'/Users/a b/bin/gh'")
        XCTAssertEqual(LibraryGitRepo.shellQuoted("/Users/a'b/bin/gh"), "'/Users/a'\\''b/bin/gh'")
    }

    /// 答不了终端提问就别问；输出固定英文（「被拒」那几句靠输出认）
    func testEnvironmentFailsInsteadOfPromptingAndKeepsGitEnglish() {
        let environment = LibraryGitRepo.environment

        XCTAssertEqual(environment["GIT_TERMINAL_PROMPT"], "0")
        XCTAssertEqual(environment["LC_ALL"], "C")
        XCTAssertEqual(environment["PATH"], ProcessInfo.processInfo.environment["PATH"], "其余环境原样带过去")
    }

    // MARK: 仓库（真 git）

    func testInitializeCreatesAnEmptyRepositoryOnTheRequestedBranch() async throws {
        let repo = makeRepo()
        let before = try await repo.isInitialized()
        XCTAssertFalse(before)

        try await repo.initialize(branch: "main")

        let after = try await repo.isInitialized()
        XCTAssertTrue(after)
        let commits = try await repo.hasCommits()
        XCTAssertFalse(commits, "刚 init：本地一个提交都没有")
        let head = try String(contentsOf: root.appending(path: ".git/HEAD"), encoding: .utf8)
        XCTAssertEqual(head.trimmingCharacters(in: .whitespacesAndNewlines), "ref: refs/heads/main")
    }

    func testStageCommitAndReportWhenThereIsNothingToCommit() async throws {
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "AI/智能体/x-abc.md")

        try await repo.stageAll()
        let first = try await repo.commit(message: "第一次")
        let hasCommit = try await repo.hasCommits()
        XCTAssertTrue(first)
        XCTAssertTrue(hasCommit)

        try await repo.stageAll()
        let again = try await repo.commit(message: "第二次")
        XCTAssertFalse(again, "没有改动：不报错，只说这次没提交")

        // 库里删一条 = 文件没了（应用把它移进废纸篓）：git 这边看到的就是删除，也算一次改动
        try FileManager.default.removeItem(at: root.appending(path: "AI/智能体/x-abc.md"))
        try await repo.stageAll()
        let removal = try await repo.commit(message: "删掉一条")
        let tracked = try git(["ls-files"], at: root)
        XCTAssertTrue(removal)
        XCTAssertTrue(tracked.isEmpty, "删掉的那条不再在仓库里")
    }

    func testCommitsAreSignedWithTheGivenAuthor() async throws {
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()
        _ = try await repo.commit(message: "第一次")

        let log = try String(contentsOf: root.appending(path: ".git/logs/HEAD"), encoding: .utf8)

        XCTAssertTrue(log.contains("someone <1234+someone@users.noreply.github.com>"), log)
    }

    func testRemoteIsNilUntilSetAndCanBeReplaced() async throws {
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        let none = try await repo.remoteURL()
        XCTAssertNil(none)

        try await repo.setRemote(url: "https://github.com/someone/curator-library.git")
        let first = try await repo.remoteURL()
        XCTAssertEqual(first, "https://github.com/someone/curator-library.git")

        try await repo.setRemote(url: "/tmp/another-origin")
        let replaced = try await repo.remoteURL()
        XCTAssertEqual(replaced, "/tmp/another-origin")
    }

    /// git 没跑成时，原因取它自己的输出（没有 origin 的推送立刻失败，不出网）
    func testAFailingCommandCarriesWhatGitSaid() async throws {
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()
        _ = try await repo.commit(message: "第一次")

        do {
            try await repo.push(branch: "main")
            XCTFail("没有 origin，推送应当失败")
        } catch let error as GitCommandError {
            XCTAssertEqual(error.command, "push")
            XCTAssertNotEqual(error.status, 0)
            XCTAssertNotEqual(error.lastLine, "没有输出", "带上 git 自己说的原因")
        }
    }

    func testPushSendsTheLocalBranchToOrigin() async throws {
        let bare = try makeBare()
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()
        _ = try await repo.commit(message: "第一次")
        try await repo.setRemote(url: bare.path)

        try await repo.push(branch: "main")

        XCTAssertEqual(try git(["rev-parse", "main"], at: bare), try git(["rev-parse", "HEAD"], at: root))
    }

    /// origin 上有本地没有的提交（网页上改过、另一台电脑推过）：推送被拒，认得出是「被拒」——
    /// 编排据此不重试、不强推，界面说「不覆盖」
    func testPushIsRejectedWhenOriginHasCommitsThisLibraryDoesNotHave() async throws {
        let bare = try makeBare()
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()
        _ = try await repo.commit(message: "第一次")
        try await repo.setRemote(url: bare.path)
        try await repo.push(branch: "main")
        _ = try letSomeoneElsePush(to: bare)

        do {
            try await repo.push(branch: "main")
            XCTFail("origin 上有本地没有的提交，推送应当被拒")
        } catch is GitPushRejectedError {
            // 认得出是「被拒」
        }
    }

    /// 远程早就有历史、本地是新的：接上之后第一个提交落在远程最新那一个后面，推得上去（快进）；
    /// 远程的文件一个都不落进库——单向，本地是事实来源
    func testAdoptingRemoteHistoryChainsTheNextCommitOntoItWithoutTouchingTheLibrary() async throws {
        let bare = try makeBare()
        let repo = makeRepo()
        try await repo.initialize(branch: "main")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()
        _ = try await repo.commit(message: "第一次")
        try await repo.setRemote(url: bare.path)
        try await repo.push(branch: "main")
        let remoteTip = try letSomeoneElsePush(to: bare)

        let fresh = scratch.appending(path: "fresh-library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        let relaunch = makeRepo(root: fresh)
        try await relaunch.initialize(branch: "main")
        try await relaunch.setRemote(url: bare.path)

        try await relaunch.adoptRemoteHistory(branch: "main")

        let adopted = try await relaunch.hasCommits()
        XCTAssertTrue(adopted)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fresh.appending(path: "a.md").path), "远程的文件不落进库")

        try writeFile("本地的新内容", at: fresh, "local.md")
        try await relaunch.stageAll()
        _ = try await relaunch.commit(message: "接上之后")

        let parent = try git(["log", "-1", "--format=%P"], at: fresh)
        XCTAssertEqual(parent, remoteTip, "新提交的父提交就是 origin 最新那一个")
        try await relaunch.push(branch: "main")
        XCTAssertEqual(try git(["rev-parse", "main"], at: bare), try git(["rev-parse", "HEAD"], at: fresh))
    }

    func testIgnoreFileIsWrittenOnceAndKeepsFinderJunkOutOfTheRepository() async throws {
        let repo = makeRepo()
        try await repo.initialize(branch: "main")

        try GitHubMirror.ensureIgnoreFile(in: root)
        try writeFile("junk", at: root, ".DS_Store")
        try writeFile("正文", at: root, "a.md")
        try await repo.stageAll()

        let tracked = try git(["ls-files"], at: root)
        XCTAssertEqual(Set(tracked.split(separator: "\n").map(String.init)), [".gitignore", "a.md"])

        try writeFile("custom\n", at: root, ".gitignore")
        try GitHubMirror.ensureIgnoreFile(in: root)
        let contents = try String(contentsOf: root.appending(path: ".gitignore"), encoding: .utf8)
        XCTAssertEqual(contents, "custom\n", "已经有的（用户改过的）不覆盖")
    }

    // MARK: 内部

    private func makeRepo(root: URL? = nil) -> LibraryGitRepo {
        LibraryGitRepo(root: root ?? self.root, author: author, credentialHelper: nil)
    }

    private func writeFile(_ text: String, at directory: URL, _ path: String) throws {
        let url = directory.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// 本地裸仓库当 origin（分支名写死，不依赖这台机器的 init.defaultBranch）
    private func makeBare() throws -> URL {
        let bare = scratch.appending(path: "origin.git")
        _ = try git(["init", "--quiet", "--bare", "--initial-branch=main", bare.path])
        return bare
    }

    /// 另一份克隆往 origin 推一个提交（相当于「有人在 GitHub 网页上改了」或另一台电脑推过）；返回 origin 的最新提交
    private func letSomeoneElsePush(to bare: URL) throws -> String {
        let other = scratch.appending(path: "other", directoryHint: .isDirectory)
        _ = try git(["clone", "--quiet", bare.path, other.path])
        try writeFile("别处写的", at: other, "b.md")
        _ = try git(["add", "--all"], at: other)
        _ = try git(["-c", "user.name=other", "-c", "user.email=other@example.invalid",
                     "commit", "--quiet", "--message", "来自别处"], at: other)
        _ = try git(["push", "--quiet", "origin", "main"], at: other)
        return try git(["rev-parse", "main"], at: bare)
    }

    /// 在测试里直接跑一条 git（准备裸仓库、在另一份克隆里造提交）；没跑成即用例失败
    private func git(_ arguments: [String], at directory: URL? = nil) throws -> String {
        let process = Process()
        process.executableURL = try XCTUnwrap(LibraryGitRepo.findGit())
        process.arguments = (directory.map { ["-C", $0.path] } ?? []) + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(process.terminationStatus, 0, "git \(arguments.first ?? "")：\(output)")
        return output
    }
}
