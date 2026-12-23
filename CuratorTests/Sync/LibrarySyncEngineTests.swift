@testable import Curator
import XCTest

// MARK: - 一轮同步：真 git，本地裸仓库当「远端」，两份克隆当两台机器

//
// 不联网、不要 gh：凭据参数不注入，署名与「关掉全局配置」都放在 GitConfiguration 里。

final class LibrarySyncEngineTests: XCTestCase {
    private var base: URL!
    private var origin: URL!
    private var machineA: URL!
    private var machineB: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory
            .appending(path: "curator-sync-\(UUID().uuidString)", directoryHint: .isDirectory)
        origin = base.appending(path: "origin.git", directoryHint: .isDirectory)
        machineA = base.appending(path: "A", directoryHint: .isDirectory)
        machineB = base.appending(path: "B", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try sh(base, ["init", "--quiet", "--bare", "--initial-branch", "main", origin.path])
        // 远端先有一个提交，两台机器都从它克隆
        let seed = base.appending(path: "seed", directoryHint: .isDirectory)
        try sh(base, ["clone", "--quiet", origin.path, seed.path])
        try "shared\n".write(to: seed.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        try "a\n".write(to: seed.appending(path: "a.md"), atomically: true, encoding: .utf8)
        try sh(seed, ["add", "-A"])
        try sh(seed, ["commit", "--quiet", "-m", "seed"])
        try sh(seed, ["push", "--quiet", "origin", "HEAD:refs/heads/main"])
        try sh(base, ["clone", "--quiet", "--branch", "main", origin.path, machineA.path])
        try sh(base, ["clone", "--quiet", "--branch", "main", origin.path, machineB.path])
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
    }

    /// 摆布置用的 git：署名带上、全局配置关掉，不随机器变。
    /// 失败就抛：摆布置坏了要在第一步停下，不让后面的步骤叠一串连坐的报错
    private func sh(_ directory: URL, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = directory
        process.arguments = [
            "-c", "user.name=Curator Test",
            "-c", "user.email=curator@test.invalid",
            "-c", "commit.gpgsign=false",
        ] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging([
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TERMINAL_PROMPT": "0",
        ]) { _, override in override }
        let errPipe = Pipe()
        process.standardError = errPipe
        try process.run()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(data: errData, encoding: .utf8) ?? ""
            throw NSError(
                domain: "LibrarySyncEngineTests",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: "git \(arguments.prefix(3).joined(separator: " ")) 失败：\(detail)"]
            )
        }
    }

    private func engine(_ root: URL) -> LibrarySyncEngine {
        var configuration = GitConfiguration()
        configuration.configArguments += ["user.name=Curator Test", "user.email=curator@test.invalid"]
        configuration.environment.merge(["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]) { _, override in override }
        return LibrarySyncEngine(git: GitClient(root: root, configuration: configuration))
    }

    private func contents(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    func testNothingToDoIsUpToDate() async {
        let outcome = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(outcome, .upToDate)
    }

    func testLocalChangeIsCommittedAndPushedThenPulledByOtherMachine() async throws {
        try "new\n".write(to: machineA.appending(path: "new.md"), atomically: true, encoding: .utf8)
        let pushed = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(pushed, .pushed(commits: 1))

        let pulled = await engine(machineB).sync(branch: "main")
        XCTAssertEqual(pulled, .pulled(changedFiles: 1))
        XCTAssertTrue(FileManager.default.fileExists(atPath: machineB.appending(path: "new.md").path))
    }

    func testDifferentFilesOnBothSidesMergeCleanly() async throws {
        // a.md 种子里是 "a"：这里必须写真不一样的内容，否则 A 没有改动可提交
        try "a 改过\n".write(to: machineA.appending(path: "a.md"), atomically: true, encoding: .utf8)
        try "b\n".write(to: machineB.appending(path: "b.md"), atomically: true, encoding: .utf8)
        _ = await engine(machineA).sync(branch: "main")

        let merged = await engine(machineB).sync(branch: "main")
        XCTAssertEqual(merged, .pulledAndPushed(changedFiles: 1, commits: 1))
        XCTAssertEqual(try contents(machineB.appending(path: "a.md")), "a 改过\n")
        _ = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(try contents(machineA.appending(path: "b.md")), "b\n")
    }

    func testRemoteDeletionIsPulled() async throws {
        try FileManager.default.removeItem(at: machineB.appending(path: "a.md"))
        _ = await engine(machineB).sync(branch: "main")

        let pulled = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(pulled, .pulled(changedFiles: 1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: machineA.appending(path: "a.md").path))
    }

    /// 同一个文件两边都改了：报冲突、中止变基——本机内容、本地提交都在，没有停在变基中途
    func testSameFileOnBothSidesReportsConflictAndKeepsLocalWork() async throws {
        try "mine\n".write(to: machineA.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        try "yours\n".write(to: machineB.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        _ = await engine(machineA).sync(branch: "main")

        let engineB = engine(machineB)
        let outcome = await engineB.sync(branch: "main")
        XCTAssertEqual(outcome, .conflict(["shared.md"]))
        XCTAssertEqual(try contents(machineB.appending(path: "shared.md")), "yours\n")
        let state = try await engineB.git.inspect()
        XCTAssertEqual(state.dirtyPathCount, 0)
        let ahead = try await engineB.git.aheadCount(branch: "main")
        XCTAssertEqual(ahead, 1)
        // 没停在变基中途：再跑一轮还是报同样的冲突，而不是「变基进行中」之类的错
        let again = await engineB.sync(branch: "main")
        XCTAssertEqual(again, .conflict(["shared.md"]))
    }

    /// 上一轮同步被打断（App 被杀）、变基停在冲突上：工作区带着冲突标记，提交也被挡住。
    /// 下一轮开头先把它退回，再照常报同一个冲突——不能卡在「变基进行中」
    func testInterruptedRebaseIsRolledBackBeforeSyncing() async throws {
        try "mine\n".write(to: machineA.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        try "yours\n".write(to: machineB.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        _ = await engine(machineA).sync(branch: "main")
        _ = await engine(machineB).sync(branch: "main")
        // 摆布置「退回之前 App 被杀」：本地提交在，变基停在冲突上
        try? sh(machineB, ["rebase", "refs/remotes/origin/main"])
        XCTAssertTrue(try contents(machineB.appending(path: "shared.md")).contains("<<<<<<<"), "摆布置：工作区里是冲突标记")

        let outcome = await engine(machineB).sync(branch: "main")

        XCTAssertEqual(outcome, .conflict(["shared.md"]))
        XCTAssertEqual(try contents(machineB.appending(path: "shared.md")), "yours\n", "先退回：文件回到本地内容")
        let state = try await engine(machineB).git.inspect()
        XCTAssertEqual(state.currentBranch, "main")
        XCTAssertFalse(state.isRebaseInProgress)
    }

    /// 取回失败（这里用把远端指到一个不存在的地址模拟）：本地提交照做，如实报失败
    func testFetchFailureKeepsLocalCommitAndReportsFailure() async throws {
        try "offline\n".write(to: machineA.appending(path: "offline.md"), atomically: true, encoding: .utf8)
        let engineA = engine(machineA)
        try await engineA.git.replaceRemote(with: base.appending(path: "nowhere.git").path)

        let outcome = await engineA.sync(branch: "main")
        guard case let .failed(failure) = outcome else {
            return XCTFail("取回失败应报 failed，实际 \(outcome)")
        }
        guard case .commandFailed = failure else {
            return XCTFail("应是命令失败，实际 \(failure)")
        }
        let state = try await engineA.git.inspect()
        XCTAssertEqual(state.dirtyPathCount, 0, "本地改动已经提交，不会丢")
        XCTAssertEqual(try contents(machineA.appending(path: "offline.md")), "offline\n")
    }

    func testDirectoryWithoutRepositoryFailsCleanly() async throws {
        let plain = base.appending(path: "plain", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        let outcome = await engine(plain).sync(branch: "main")
        XCTAssertEqual(outcome, .failed(.notLinked))
    }

    func testCommitMessageMatchesMirrorFormat() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2026, month: 12, day: 23, hour: 6, minute: 11)
        ))
        XCTAssertEqual(LibrarySyncEngine.commitMessage(at: date), "Curator 同步 2026-12-23 06:11")
    }

    func testIgnoreFileIsCreatedOnceAndLeftAlone() throws {
        let root = base.appending(path: "ignore", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try LibrarySyncEngine.ensureIgnoreFile(at: root)
        XCTAssertEqual(try contents(root.appending(path: ".gitignore")), ".DS_Store\n")
        try "*.tmp\n".write(to: root.appending(path: ".gitignore"), atomically: true, encoding: .utf8)
        try LibrarySyncEngine.ensureIgnoreFile(at: root)
        XCTAssertEqual(try contents(root.appending(path: ".gitignore")), "*.tmp\n", "已有的 .gitignore 不动")
    }
}
