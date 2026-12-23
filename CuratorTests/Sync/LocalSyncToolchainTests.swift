@testable import Curator
import XCTest

// MARK: - 接入（LocalSyncToolchain）：真 git，本地裸仓库当远端

//
// 重点在「目录里已有内容、还不是仓库」怎么接上远端历史：文件不动，本地真正的改动留给随后的一轮同步。

final class LocalSyncToolchainTests: XCTestCase {
    private var base: URL!
    private var origin: URL!
    private var seed: URL!
    private var toolchain: LocalSyncToolchain!
    /// 远端的第一个提交：a.md = a1、b.md = b1
    private var firstSnapshot: String!
    /// 远端的第二个提交（setUp 结束时的远端最新）：a.md = a2、新增 c.md
    private var secondSnapshot: String!

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory
            .appending(path: "curator-toolchain-\(UUID().uuidString)", directoryHint: .isDirectory)
        origin = base.appending(path: "origin.git", directoryHint: .isDirectory)
        seed = base.appending(path: "seed", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try git(base, ["init", "--quiet", "--bare", "--initial-branch", "main", origin.path])
        try git(base, ["clone", "--quiet", origin.path, seed.path])
        try write(seed, ".gitignore", ".DS_Store\n")
        try write(seed, "a.md", "a1\n")
        try write(seed, "b.md", "b1\n")
        try commit(seed)
        firstSnapshot = try git(seed, ["rev-parse", "HEAD"])
        try write(seed, "a.md", "a2\n")
        try write(seed, "c.md", "c\n")
        try commit(seed)
        secondSnapshot = try git(seed, ["rev-parse", "HEAD"])
        try git(seed, ["push", "--quiet", "origin", "HEAD:refs/heads/main"])

        // 远端地址换成这个本地裸仓库：不要凭据、不联网
        let originPath = origin.path
        toolchain = LocalSyncToolchain(ghExecutable: nil, remoteURL: { _ in originPath })
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
    }

    // MARK: 目录里已有内容、还不是仓库

    func testFolderMatchingRemoteHeadIsAdoptedAsIs() async throws {
        let library = try makeFolder([
            ".gitignore": ".DS_Store\n", "a.md": "a2\n", "b.md": "b1\n", "c.md": "c\n",
        ])

        try await toolchain.link(root: library, repository: "me/library", branch: "main")

        XCTAssertEqual(try git(library, ["rev-parse", "HEAD"]), secondSnapshot, "历史接在远端最新那个提交上")
        XCTAssertEqual(try status(library), [], "文件夹就是这个提交的内容：没有任何差别")
        XCTAssertEqual(try git(library, ["rev-parse", "--abbrev-ref", "@{upstream}"]), "origin/main")
    }

    /// 文件夹取自较早的快照、之后本地改过：接在那个较早的提交上，本地真正的改动留着没提交。
    /// 随后一轮同步把它提交、变基到远端最新——远端改过的文件取远端的，本地改的保留
    func testFolderFromOlderSnapshotKeepsOnlyRealLocalChanges() async throws {
        let library = try makeFolder([".gitignore": ".DS_Store\n", "a.md": "a1\n", "b.md": "b-local\n"])

        try await toolchain.link(root: library, repository: "me/library", branch: "main")

        XCTAssertEqual(try git(library, ["rev-parse", "HEAD"]), firstSnapshot)
        XCTAssertEqual(try status(library), [" M b.md"], "a.md 没被当成本地改动")
        XCTAssertEqual(try contents(library, "b.md"), "b-local\n", "文件一个没动")

        let outcome = await engine(library).sync(branch: "main")
        XCTAssertEqual(outcome, .pushed(commits: 1))
        XCTAssertEqual(try contents(library, "a.md"), "a2\n")
        XCTAssertEqual(try contents(library, "b.md"), "b-local\n")
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.appending(path: "c.md").path))
    }

    /// 两边改了同一个文件：只有它冲突；这一轮作废，本地内容原样
    func testFolderFromOlderSnapshotConflictsOnlyWhereBothSidesChanged() async throws {
        let library = try makeFolder([".gitignore": ".DS_Store\n", "a.md": "a-local\n", "b.md": "b1\n"])
        try await toolchain.link(root: library, repository: "me/library", branch: "main")

        let outcome = await engine(library).sync(branch: "main")

        XCTAssertEqual(outcome, .conflict(["a.md"]))
        XCTAssertEqual(try contents(library, "a.md"), "a-local\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.appending(path: "c.md").path), "远端的新文件没有进来：整轮作废")
    }

    /// 文件夹比远端旧、本地什么都没改（另一台机器先推过）：追上远端，而不是把没动过的文件当成本地改动、盖掉远端
    func testStaleFolderWithoutLocalChangesCatchesUpInsteadOfReverting() async throws {
        try write(seed, "b.md", "b-remote\n")
        try commit(seed)
        try git(seed, ["push", "--quiet", "origin", "HEAD:refs/heads/main"])
        let library = try makeFolder([".gitignore": ".DS_Store\n", "a.md": "a1\n", "b.md": "b1\n"])

        try await toolchain.link(root: library, repository: "me/library", branch: "main")

        XCTAssertEqual(try git(library, ["rev-parse", "HEAD"]), firstSnapshot, "基点是最像这份内容的那一个")
        XCTAssertEqual(try status(library), [])

        let outcome = await engine(library).sync(branch: "main")
        XCTAssertEqual(outcome, .upToDate)
        XCTAssertEqual(try contents(library, "a.md"), "a2\n")
        XCTAssertEqual(try contents(library, "b.md"), "b-remote\n", "远端的改动留住了")
    }

    // MARK: 目录已经是仓库

    func testExistingCloneKeepsItsHistoryAndUncommittedChanges() async throws {
        let library = base.appending(path: "library", directoryHint: .isDirectory)
        try git(base, ["clone", "--quiet", "--branch", "main", origin.path, library.path])
        try write(library, "b.md", "b-local\n")

        try await toolchain.link(root: library, repository: "me/library", branch: "main")

        XCTAssertEqual(try git(library, ["rev-parse", "HEAD"]), secondSnapshot)
        XCTAssertEqual(try git(library, ["remote", "get-url", "origin"]), origin.path)
        XCTAssertEqual(try status(library), [" M b.md"], "已有的未提交改动原样留着")
    }

    // MARK: 新建的空仓库

    /// 远端还没有这个分支：接上远端就好，内容留给第一轮同步提交、推上去
    func testRepositoryWithoutBranchLeavesFilesForFirstSync() async throws {
        let empty = base.appending(path: "empty.git", directoryHint: .isDirectory)
        try git(base, ["init", "--quiet", "--bare", "--initial-branch", "main", empty.path])
        let library = try makeFolder(["a.md": "a\n"])
        let emptyPath = empty.path
        let freshRepository = LocalSyncToolchain(ghExecutable: nil, remoteURL: { _ in emptyPath })

        try await freshRepository.link(root: library, repository: "me/library", branch: "main")

        XCTAssertEqual(try git(library, ["symbolic-ref", "--short", "HEAD"]), "main")
        let head = try await GitClient(root: library).headCommit()
        XCTAssertNil(head, "还没有提交")
        XCTAssertEqual(try status(library), ["?? .gitignore", "?? a.md"], "接入时写进来的 .gitignore 也一起等着提交")

        let outcome = await engine(library).sync(branch: "main")
        XCTAssertEqual(outcome, .pushed(commits: 1))
    }

    // MARK: 凭据与失败原因

    /// 私有仓库的克隆、取回都要凭据：引擎之外这两条接入路径的 git 同样带 gh 凭据助手
    func testCloneAndFetchCarryGhCredentials() async throws {
        let recorder = RecordingRunner { spec in
            spec.arguments.contains("clone")
                ? CommandResult(exitCode: 128, stdout: "", stderr: "stop here", timedOut: false)
                : CommandResult(exitCode: 0, stdout: "", stderr: "", timedOut: false)
        }
        let credentialed = LocalSyncToolchain(ghExecutable: "/tools/gh", runner: recorder)
        let credentialThroughGH = "credential.helper=!\"/tools/gh\" auth git-credential"

        let root = base.appending(path: "empty-library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        do {
            try await credentialed.clone(root: root, repository: "me/library", branch: "main")
            XCTFail("假运行器让 clone 失败，这里不该成功")
        } catch {}

        let clone = try XCTUnwrap(recorder.specs.first)
        XCTAssertEqual(clone.executable, "/usr/bin/git")
        XCTAssertTrue(clone.arguments.contains(credentialThroughGH), "克隆带 gh 凭据")
        XCTAssertTrue(clone.arguments.contains("https://github.com/me/library.git"))

        try await credentialed.link(root: root, repository: "me/library", branch: "main")
        let fetch = try XCTUnwrap(recorder.specs.first { $0.arguments.contains("fetch") })
        XCTAssertTrue(fetch.arguments.contains(credentialThroughGH), "接入时的取回带 gh 凭据")
        let clearing = try XCTUnwrap(fetch.arguments.firstIndex(of: "credential.helper="))
        let ghHelper = try XCTUnwrap(fetch.arguments.firstIndex(of: credentialThroughGH))
        XCTAssertLessThan(clearing, ghHelper, "先清掉系统 / 全局配的凭据助手，再指到 gh")
    }

    /// 界面拿到的是一句看得懂的原因，不是「Curator.GitClientError error 1」
    func testSetupFailuresBecomeReadableMessages() {
        XCTAssertEqual(SyncSetupError.message(for: GitClientError.failed(command: "fetch", detail: "fatal: 连不上")), "fatal: 连不上")
        XCTAssertEqual(SyncSetupError.message(for: GitClientError.timedOut(command: "fetch")), "连 GitHub 超时")
        XCTAssertEqual(SyncSetupError.message(for: GitHubClientError.failed(detail: "HTTP 502")), "HTTP 502")
        XCTAssertEqual(SyncSetupError.message(for: GitHubClientError.timedOut(command: "repo view")), "连 GitHub 超时（repo view）")
        XCTAssertEqual(SyncSetupError.message(for: SyncSetupError.repositoryNotFound("me/x")), "找不到仓库 me/x，或没有权限")
        XCTAssertEqual(SyncSetupError.message(for: NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: "系统说的"])), "系统说的")
    }

    // MARK: 摆布置

    /// 建一个普通文件夹（不是仓库）并放进给定文件
    private func makeFolder(_ files: [String: String]) throws -> URL {
        let library = base.appending(path: "library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        for (name, text) in files {
            try write(library, name, text)
        }
        return library
    }

    private func write(_ directory: URL, _ name: String, _ text: String) throws {
        try text.write(to: directory.appending(path: name), atomically: true, encoding: .utf8)
    }

    private func contents(_ directory: URL, _ name: String) throws -> String {
        try String(contentsOf: directory.appending(path: name), encoding: .utf8)
    }

    private func commit(_ directory: URL) throws {
        try git(directory, ["add", "-A"])
        try git(directory, ["commit", "--quiet", "-m", "snapshot"])
    }

    private func status(_ directory: URL) throws -> [String] {
        let text = try git(directory, ["status", "--porcelain"])
        return text.isEmpty ? [] : text.split(separator: "\n").map(String.init)
    }

    /// 摆布置用的 git：署名带上、全局配置关掉，不随机器变。失败就抛，不让后面的步骤叠一串连坐的报错
    private func git(_ directory: URL, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = directory
        process.arguments = [
            "-c", "user.name=Curator Test",
            "-c", "user.email=curator@test.invalid",
            "-c", "commit.gpgsign=false",
            "-c", "core.quotePath=false",
        ] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging([
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TERMINAL_PROMPT": "0",
        ]) { _, override in override }
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(
                domain: "LocalSyncToolchainTests",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: "git \(arguments.prefix(3).joined(separator: " ")) 失败：\(String(data: errData, encoding: .utf8) ?? "")"]
            )
        }
        // 只去末尾换行：status --porcelain 每行开头的空格是状态的一部分，不能顺手削掉
        return String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .newlines) ?? ""
    }

    /// 一轮同步用的引擎（接上之后跑）：不带凭据——远端是本地裸仓库
    private func engine(_ root: URL) -> LibrarySyncEngine {
        var configuration = GitConfiguration()
        configuration.configArguments += ["user.name=Curator Test", "user.email=curator@test.invalid"]
        configuration.environment.merge(["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]) { _, override in override }
        return LibrarySyncEngine(git: GitClient(root: root, configuration: configuration))
    }
}

/// 记下每条命令，按给定规则回结果——用来看「跑了什么命令、带了什么参数」
private final class RecordingRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [CommandSpec] = []
    private let answer: @Sendable (CommandSpec) -> CommandResult

    init(answer: @escaping @Sendable (CommandSpec) -> CommandResult) {
        self.answer = answer
    }

    func run(_ spec: CommandSpec) async throws -> CommandResult {
        lock.withLock { recorded.append(spec) }
        return answer(spec)
    }

    var specs: [CommandSpec] {
        lock.withLock { recorded }
    }
}
