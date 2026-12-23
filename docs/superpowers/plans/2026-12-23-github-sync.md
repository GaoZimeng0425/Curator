# GitHub 同步 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 资料库目录作为 git 仓库与 GitHub 私有仓库自动同步（启动 / 定时 / 写入后 / 手动 / 退出前），设置里新增「GitHub 同步」分类，gh 没装只出安装提示。

**Architecture:** App 起子进程跑本机 git，凭据经 gh（`gh auth git-credential`），自己不存 token。只有一种动作「一轮同步」= 提交本地改动 → fetch → rebase → push → 重新读盘。`GitHubSyncCenter`（主线程、可观察）管设置、界面状态与调度；`LibrarySyncEngine`（actor）串行执行一轮；`GitClient` / `GitHubCLI` 是无状态的命令面；`ProcessCommandRunner` 封子进程。

**Tech Stack:** Swift 6 严格并发（App target `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`）、SwiftUI 系统 Form 设置面板、XCTest；外部依赖只有本机 `git` 与 `gh`。

**Spec:** `design/requirements-20261105/requirements.md` §4.5（2026-12-23 用户裁决）；面板控件登记见 §5.7。

## Global Constraints

- 验证口径（`AGENTS.md`）：**不单独跑测试**；本轮末尾 `./build.sh` 全绿才算完成。本计划没有「跑单个测试」的步骤。
- **不提交**：文档与代码放同一个提交，是否提交由用户决定。
- 新增了文件，构建前必须 `xcodegen generate`。
- 格式：改完跑 `swiftformat Curator CuratorTests`（Swift 6、4 空格）；swiftlint 行宽警告 160 / 报错 280，类型体长报错 400。
- 并发：非主线程的类型显式 `nonisolated`（与 `FileStore` 同写法）；跨 actor 只传 Sendable。
- 界面：设置面板只用系统 Form 控件；说明进分组底注 `SettingsFooter`；**不在根视图设全局 tint**；错误色 `Design.Palette.danger`；命令字 `Design.Font.settingsCommand`。
- 数值照规范 §4.5：启动最多等 30 秒；倒计时 10 秒；冷却 10 秒；退避翻倍封顶 60 分钟；查状态 20 秒；取推 180 秒；克隆 1200 秒；退出最多等 10 秒；间隔 15 / 30 / 60 / 120，默认 30。
- git 全程：`GIT_TERMINAL_PROMPT=0`、`commit.gpgsign=false`、`core.quotePath=false`。

## 文件结构

| 文件 | 职责 |
|---|---|
| `Curator/Sync/CommandRunner.swift`（新） | 一条子进程命令的 spec / 结果 / 跑法（并发读输出、时限杀进程） |
| `Curator/Sync/GitClient.swift`（新） | 在资料库根目录跑 git：查状态、提交、取回、变基、推送、接入 |
| `Curator/Sync/LibrarySyncEngine.swift`（新） | 一轮同步的原语与五种结局 |
| `Curator/Sync/GitHubCLI.swift`（新） | 找 gh、登录态、校验 / 建仓库 |
| `Curator/Sync/SyncToolchain.swift`（新） | 同步要用的「外部世界」协议 + 本机实现（探测环境、关联、克隆、造引擎） |
| `Curator/Sync/GitHubSyncCenter.swift`（新） | 设置、界面状态、调度（主线程） |
| `Curator/Views/GitHubSyncSettingsPane.swift`（新） | 设置 › GitHub 同步 面板 |
| `Curator/Wiki/WikiLibrary.swift`（改） | 写盘通知 `onWrite` |
| `Curator/App/CuratorApp.swift`（改） | 创建并注入同步中心、退出前同步 |
| `Curator/Views/Wiki/WikiSceneView.swift`（改） | 启动先同步再读盘 |
| `Curator/Views/SettingsView.swift`、`Curator/Views/SettingsPanes.swift`（改） | 注册分类；`SettingsFooter` 放开共用 |
| `CuratorTests/Sync/*.swift`（新，4 个） | 对应单测 |

---

### Task 1: 子进程命令面 `CommandRunner`

**Files:**
- Create: `Curator/Sync/CommandRunner.swift`
- Test: `CuratorTests/Sync/CommandRunnerTests.swift`

**Interfaces:**
- Produces:
  - `nonisolated struct CommandSpec: Sendable { executable: String; arguments: [String]; currentDirectory: URL?; environment: [String: String]; timeout: TimeInterval }`，`init(executable:arguments:currentDirectory:environment:timeout:)`，`timeout <= 0` = 不限时
  - `nonisolated struct CommandResult: Sendable, Equatable { exitCode: Int32; stdout: String; stderr: String; timedOut: Bool }`，`isSuccess`、`failureDescription`
  - `nonisolated protocol CommandRunning: Sendable { func run(_ spec: CommandSpec) async throws -> CommandResult }`
  - `nonisolated struct ProcessCommandRunner: CommandRunning`，阻塞实现 `static func runBlocking(_:) throws -> CommandResult`

- [ ] **Step 1: 写测试**

```swift
@testable import Curator
import XCTest

/// 真起子进程：/bin 下的 echo / sh / sleep 在任何机器上都有
final class CommandRunnerTests: XCTestCase {
    private let runner = ProcessCommandRunner()

    func testCapturesStdoutAndExitCode() async throws {
        let result = try await runner.run(CommandSpec(executable: "/bin/echo", arguments: ["hello"], timeout: 10))
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.stdout, "hello\n")
        XCTAssertEqual(result.exitCode, 0)
    }

    func testReportsNonZeroExitAndStderr() async throws {
        let result = try await runner.run(CommandSpec(executable: "/bin/sh", arguments: ["-c", "echo oops 1>&2; exit 3"], timeout: 10))
        XCTAssertFalse(result.isSuccess)
        XCTAssertEqual(result.exitCode, 3)
        XCTAssertEqual(result.stderr, "oops\n")
        XCTAssertEqual(result.failureDescription, "oops")
    }

    func testTimeoutKillsTheProcess() async throws {
        let result = try await runner.run(CommandSpec(executable: "/bin/sleep", arguments: ["5"], timeout: 0.3))
        XCTAssertTrue(result.timedOut)
        XCTAssertFalse(result.isSuccess)
    }

    func testRunsInWorkingDirectoryWithExtraEnvironment() async throws {
        let result = try await runner.run(CommandSpec(
            executable: "/bin/sh",
            arguments: ["-c", "pwd; echo $CURATOR_PROBE"],
            currentDirectory: URL(fileURLWithPath: "/"),
            environment: ["CURATOR_PROBE": "on"],
            timeout: 10
        ))
        XCTAssertEqual(result.stdout, "/\non\n")
    }
}
```

- [ ] **Step 2: 实现**（`Curator/Sync/CommandRunner.swift`）

要点：阻塞等待放进 `Task.detached(priority: .utility)`，不占主线程；两路输出用 `readabilityHandler` 边跑边读（任一路写满管道进程就不退），累积器 `PipeCollector`（`NSLock` 保护的 `Data`，`@unchecked Sendable`）；到时限先 `terminate()`，3 秒后仍未退 `kill(SIGKILL)`；进程退出后摘掉 handler、`readDataToEndOfFile()` 读干净尾巴；`exitCode = process.terminationStatus`，`timedOut = 是否到了时限`。最小环境 `baseEnvironment`：`PATH` = `/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin`，另给 `HOME` / `USER` / `LANG` / `LC_ALL=en_US.UTF-8`，调用方的 environment 叠在其上。`failureDescription`：stderr 优先、空则 stdout，压成一行、截到 400 字。

---

### Task 2: git 命令面 `GitClient`

**Files:**
- Create: `Curator/Sync/GitClient.swift`
- Test: `CuratorTests/Sync/GitClientTests.swift`

**Interfaces:**
- Consumes: Task 1 的 `CommandSpec` / `CommandResult` / `CommandRunning` / `ProcessCommandRunner`
- Produces:
  - `nonisolated struct GitIdentity: Sendable, Equatable { name: String; email: String }`
  - `nonisolated struct GitConfiguration: Sendable`：`executable = "/usr/bin/git"`、`configArguments: [String]`（默认 `["commit.gpgsign=false", "core.quotePath=false"]`）、`environment`（默认 `["GIT_TERMINAL_PROMPT": "0"]`）、`statusTimeout = 20`、`transferTimeout = 180`、`cloneTimeout = 1200`；`static func github(ghExecutable: String, identity: GitIdentity?) -> GitConfiguration`（加 `credential.helper=` 清空 + `credential.helper=!"<gh>" auth git-credential`，有身份再加 `user.name` / `user.email`）
  - `nonisolated struct GitRepositoryState: Sendable, Equatable { isRepository: Bool; currentBranch: String?; remoteURL: String?; dirtyPathCount: Int }`
  - `nonisolated enum GitClientError: Error, Equatable, Sendable { timedOut(command:), failed(command:detail:) }`
  - `nonisolated struct GitClient: Sendable`，`init(root:configuration:runner:)`，方法全部 `async throws`：
    `inspect() -> GitRepositoryState`、`dirtyPaths() -> [String]`、`headCommit() -> String?`、`upstreamCommit(branch:) -> String?`、`aheadCount(branch:) -> Int`、`changedFileCount(from:to:) -> Int`、`stageAllAndCommit(message:) -> Bool`、`fetch()`、`rebase(ontoBranch:) -> [String]`（冲突文件，空 = 干净）、`abortRebase()`、`push(branch:)`、`initialize(branch:)`、`replaceRemote(with:)`、`renameCurrentBranch(to:)`、`setUpstream(branch:)`、`clone(url:into:branch:)`、`configValue(_ key: String) async throws -> String?`（没设 = nil）
  - `nonisolated enum SystemTools { static let gitPath = "/usr/bin/git"; static func hasGit(runner:) async -> Bool }`（用 `xcode-select -p` 判断——不弹安装窗；`/usr/bin/git` 的转发壳会弹）

- [ ] **Step 1: 写测试**（真 git + 临时目录；隔离全局配置）

```swift
@testable import Curator
import XCTest

/// 真 /usr/bin/git 在临时目录里跑。配置里带署名并关掉全局 / 系统配置，结果不随机器变
final class GitClientTests: XCTestCase {
    private var directory: URL!
    private var git: GitClient!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-git-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var configuration = GitConfiguration()
        configuration.configArguments += ["user.name=Curator Test", "user.email=curator@test.invalid"]
        configuration.environment += ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
        git = GitClient(root: directory, configuration: configuration)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testPlainDirectoryIsNotARepository() async throws {
        let state = try await git.inspect()
        XCTAssertFalse(state.isRepository)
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
        let again = try await git.stageAllAndCommit(message: "空")
        XCTAssertFalse(again, "没有改动就不提交")
    }

    func testConfigValueIsNilWhenUnset() async throws {
        try await git.initialize(branch: "main")
        let value = try await git.configValue("user.signingkey")
        XCTAssertNil(value)
    }
}
```

- [ ] **Step 2: 实现**

每条命令 = `["-C", root.path] + configArguments.flatMap { ["-c", $0] } + arguments`，`currentDirectory = root`，`environment = configuration.environment`。`run(_:timeout:)` 只在超时时抛；`git(_:timeout:)` 额外要求退出码 0，成功回去首尾空白的 stdout。`rev-parse --verify --quiet <rev>` 不存在时退出码非 0 → `nil`。`stageAllAndCommit`：先 `status --porcelain`，空 = `false`；`add -A` → `commit -m`，输出含 `nothing to commit` 也算 `false`。`rebase(ontoBranch:)`：远端没有该分支 = `[]`；`rebase refs/remotes/origin/<branch>` 失败时查 `diff --name-only --diff-filter=U`，非空 = 冲突文件（**停在变基中途，由调用方 abort**），为空才抛错。`push` = `push origin HEAD:refs/heads/<branch>`。`initialize` = `init --quiet` + `symbolic-ref HEAD refs/heads/<branch>`。`renameCurrentBranch`：先 `branch -m <branch>`，失败且 `headCommit() == nil`（还没提交过）再 `symbolic-ref`。`clone` = `clone --quiet --branch <branch> <url> <dir>`，时限取 `cloneTimeout`。

---

### Task 3: 一轮同步 `LibrarySyncEngine`

**Files:**
- Create: `Curator/Sync/LibrarySyncEngine.swift`
- Test: `CuratorTests/Sync/LibrarySyncEngineTests.swift`

**Interfaces:**
- Consumes: Task 2 的 `GitClient`
- Produces:
  - `nonisolated enum SyncFailure: Error, Sendable, Equatable, CustomStringConvertible { notLinked; branchMismatch(local:expected:); timedOut(command:); commandFailed(command:detail:); tool(String) }`
  - `nonisolated enum SyncOutcome: Sendable, Equatable { upToDate; pulled(changedFiles: Int); pushed(commits: Int); pulledAndPushed(changedFiles: Int, commits: Int); conflict([String]); failed(SyncFailure) }`
  - `nonisolated protocol LibrarySyncEngineProtocol: Sendable { func sync(branch: String) async -> SyncOutcome }`
  - `actor LibrarySyncEngine: LibrarySyncEngineProtocol`，`init(git: GitClient, now: @escaping @Sendable () -> Date = { .now() })`；`nonisolated static func commitMessage(at:) -> String`（`Curator 同步 yyyy-MM-dd HH:mm`，本地时区）；`nonisolated static func ensureIgnoreFile(at root: URL) throws`（没有 `.gitignore` 就写一行 `.DS_Store`；有则不动）

- [ ] **Step 1: 写测试**

```swift
@testable import Curator
import XCTest

/// 真 git：本地裸仓库当「远端」，两份克隆当两台机器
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
        try sh(base, ["init", "--quiet", "--bare", "-b", "main", origin.path])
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

    /// 测试里的 git：署名带上、全局配置关掉，不随机器变
    private func sh(_ directory: URL, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = directory
        process.arguments = ["-c", "user.name=Curator Test", "-c", "user.email=curator@test.invalid", "-c", "commit.gpgsign=false"] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging([
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0",
        ]) { _, override in override }
        let errPipe = Pipe()
        process.standardError = errPipe
        try process.run()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "git \(arguments.joined(separator: " ")) 失败：\(String(decoding: errData, as: UTF8.self))")
    }

    private func engine(_ root: URL) -> LibrarySyncEngine {
        var configuration = GitConfiguration()
        configuration.configArguments += ["user.name=Curator Test", "user.email=curator@test.invalid"]
        configuration.environment += ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
        return LibrarySyncEngine(git: GitClient(root: root, configuration: configuration))
    }

    func testNothingToDoIsUpToDate() async {
        let outcome = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(outcome, .upToDate)
    }

    func testLocalChangeIsCommittedAndPushedThenPulledByOtherMachine() async throws {
        try "new\n".write(to: machineA.appending(path: "new.md"), atomically: true, encoding: .utf8)
        XCTAssertEqual(await engine(machineA).sync(branch: "main"), .pushed(commits: 1))

        XCTAssertEqual(await engine(machineB).sync(branch: "main"), .pulled(changedFiles: 1))
        XCTAssertTrue(FileManager.default.fileExists(atPath: machineB.appending(path: "new.md").path))
    }

    func testDifferentFilesOnBothSidesMergeCleanly() async throws {
        try "a\n".write(to: machineA.appending(path: "a.md"), atomically: true, encoding: .utf8)
        try "b\n".write(to: machineB.appending(path: "b.md"), atomically: true, encoding: .utf8)
        _ = await engine(machineA).sync(branch: "main")

        XCTAssertEqual(await engine(machineB).sync(branch: "main"), .pulledAndPushed(changedFiles: 1, commits: 1))
        XCTAssertEqual(try String(contentsOf: machineB.appending(path: "a.md"), encoding: .utf8), "a\n")
        _ = await engine(machineA).sync(branch: "main")
        XCTAssertEqual(try String(contentsOf: machineA.appending(path: "b.md"), encoding: .utf8), "b\n")
    }

    func testRemoteDeletionIsPulled() async throws {
        try FileManager.default.removeItem(at: machineB.appending(path: "a.md"))
        _ = await engine(machineB).sync(branch: "main")

        XCTAssertEqual(await engine(machineA).sync(branch: "main"), .pulled(changedFiles: 1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: machineA.appending(path: "a.md").path))
    }

    func testSameFileOnBothSidesReportsConflictAndKeepsLocalWork() async throws {
        try "mine\n".write(to: machineA.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        try "yours\n".write(to: machineB.appending(path: "shared.md"), atomically: true, encoding: .utf8)
        _ = await engine(machineA).sync(branch: "main")

        XCTAssertEqual(await engine(machineB).sync(branch: "main"), .conflict(["shared.md"]))
        // 资料库回到这一轮之前：本机内容还在、本地提交还在、没有停在变基中途
        XCTAssertEqual(try String(contentsOf: machineB.appending(path: "shared.md"), encoding: .utf8), "yours\n")
        let state = try await engine(machineB).git.inspect()
        XCTAssertEqual(state.dirtyPathCount, 0)
        XCTAssertEqual(try await engine(machineB).git.aheadCount(branch: "main"), 1)
    }

    func testDirectoryWithoutRepositoryFailsCleanly() async throws {
        let plain = base.appending(path: "plain", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        XCTAssertEqual(await engine(plain).sync(branch: "main"), .failed(.notLinked))
    }

    func testCommitMessageMatchesMirrorFormat() {
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = 23; components.hour = 6; components.minute = 11
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: components)!
        XCTAssertEqual(LibrarySyncEngine.commitMessage(at: date), "Curator 同步 2026-12-23 06:11")
    }

    func testIgnoreFileIsCreatedOnceAndLeftAlone() throws {
        let root = base.appending(path: "ignore", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try LibrarySyncEngine.ensureIgnoreFile(at: root)
        XCTAssertEqual(try String(contentsOf: root.appending(path: ".gitignore"), encoding: .utf8), ".DS_Store\n")
        try "*.tmp\n".write(to: root.appending(path: ".gitignore"), atomically: true, encoding: .utf8)
        try LibrarySyncEngine.ensureIgnoreFile(at: root)
        XCTAssertEqual(try String(contentsOf: root.appending(path: ".gitignore"), encoding: .utf8), "*.tmp\n", "已有的 .gitignore 不动")
    }
}
```

- [ ] **Step 2: 实现** `actor LibrarySyncEngine`

```swift
func sync(branch: String) async -> SyncOutcome {
    do {
        let state = try await git.inspect()
        guard state.isRepository, state.remoteURL != nil else { return .failed(.notLinked) }
        if let local = state.currentBranch, !local.isEmpty, local != branch {
            return .failed(.branchMismatch(local: local, expected: branch))
        }
        let upstreamBefore = try await git.upstreamCommit(branch: branch)
        _ = try await git.stageAllAndCommit(message: Self.commitMessage(at: now()))
        try await git.fetch()
        let upstreamAfter = try await git.upstreamCommit(branch: branch)
        let conflicts = try await git.rebase(ontoBranch: branch)
        if !conflicts.isEmpty {
            try? await git.abortRebase()
            return .conflict(conflicts)
        }
        var changedFiles = 0
        if let upstreamBefore, let upstreamAfter, upstreamBefore != upstreamAfter {
            changedFiles = try await git.changedFileCount(from: upstreamBefore, to: upstreamAfter)
        }
        let ahead = try await git.aheadCount(branch: branch)
        if ahead > 0 { try await git.push(branch: branch) }
        switch (changedFiles > 0, ahead > 0) {
        case (false, false): return .upToDate
        case (true, false): return .pulled(changedFiles: changedFiles)
        case (false, true): return .pushed(commits: ahead)
        case (true, true): return .pulledAndPushed(changedFiles: changedFiles, commits: ahead)
        }
    } catch let failure as SyncFailure {
        return .failed(failure)
    } catch let error as GitClientError {
        return .failed(Self.translate(error))
    } catch {
        return .failed(.tool(error.localizedDescription))
    }
}
```
`git` 声明为 `let git: GitClient`（非私有，测试读得到）。`translate`：`.timedOut(command:)` → `.timedOut(command:)`；`.failed` → `.commandFailed(command:detail:)`。`SyncFailure.description`（给界面）：`notLinked` =「资料库目录没有关联仓库」；`branchMismatch` =「当前分支是 X，不是 Y」；`timedOut` =「连 GitHub 超时」；`commandFailed` / `tool` = 原因原文。

---

### Task 4: gh 与「外部世界」`GitHubCLI` + `SyncToolchain`

**Files:**
- Create: `Curator/Sync/GitHubCLI.swift`、`Curator/Sync/SyncToolchain.swift`
- Test: `CuratorTests/Sync/GitHubCLITests.swift`

**Interfaces:**
- Consumes: Task 1（runner）、Task 2（`GitClient` / `GitConfiguration` / `GitRepositoryState` / `SystemTools`）、Task 3（engine）
- Produces:
  - `nonisolated struct GitHubRepository: Sendable, Equatable { nameWithOwner: String; defaultBranch: String }`
  - `nonisolated struct GitHubCLI: Sendable`：`init(executable:runner:timeout:)`；`static let installCommand = "brew install gh"`、`static let loginCommand = "gh auth login"`、`static let installPage: URL`（`https://github.com/cli-cli#installation`）；`static func locate(in: [String], fileManager:) -> String?`；`static var defaultSearchDirectories: [String]`；`isLoggedIn() async throws -> Bool`、`loginName() async throws -> String?`、`accountID() async throws -> String?`、`repository(named:) async throws -> GitHubRepository?`（找不到 / 没权限 = nil；连不上 = 抛 `GitHubClientError.failed`）、`createPrivateRepository(named:) async throws`
  - `nonisolated enum GitHubClientError: Error, Equatable, Sendable { timedOut(command:); failed(detail:) }`
  - `nonisolated static func GitHubRepoName.normalize(_ input: String, login: String) -> String?`：只给仓库名就补 `login/`；不是 `字母数字_.-/字母数字_.-` = nil
  - `nonisolated static func GitHubRepoName.webURL(for repo: String) -> URL?`、`httpsRemoteURL(for repo: String) -> String`（`https://github.com/<repo>.git`）
  - `nonisolated enum SyncEnvironment: Sendable, Equatable { unknown; missingGit; missingGitHubCLI; notLoggedIn; ready(login: String) }`
  - `nonisolated enum SyncSetupError: Error, Equatable, Sendable { environmentUnavailable(SyncEnvironment); repositoryNameInvalid; repositoryNotFound(String); tool(String) }`
  - `nonisolated protocol SyncToolchain: Sendable`：`detectEnvironment() async -> SyncEnvironment`、`repository(named:login:) async throws -> GitHubRepository`、`createPrivateRepository(named:login:) async throws -> String`、`link(root:repository:branch:) async throws`、`clone(root:repository:branch:) async throws`、`inspect(root:) async throws -> GitRepositoryState`、`makeEngine(root:) async throws -> any LibrarySyncEngineProtocol`
  - `nonisolated struct LocalSyncToolchain: SyncToolchain`，`init(ghExecutable: String? = GitHubCLI.locate(in: GitHubCLI.defaultSearchDirectories), runner: any CommandRunning = ProcessCommandRunner())`

- [ ] **Step 1: 写测试**

```swift
@testable import Curator
import XCTest

final class GitHubCLITests: XCTestCase {
    func testLocateFindsExecutableInGivenDirectories() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-gh-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertEqual(GitHubCLI.locate(in: ["/nonexistent", directory.path]), nil)
        let gh = directory.appending(path: "gh")
        try "#!/bin/sh\n".write(to: gh, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gh.path)
        XCTAssertEqual(GitHubCLI.locate(in: ["/nonexistent", directory.path]), gh.path)
    }

    func testRepositoryNameIsNormalizedOrRejected() {
        XCTAssertEqual(GitHubRepoName.normalize("library", login: "me"), "me/library")
        XCTAssertEqual(GitHubRepoName.normalize("me/library", login: "me"), "me/library")
        XCTAssertEqual(GitHubRepoName.normalize(" https://github.com/me/library.git ", login: "me"), "me/library")
        XCTAssertNil(GitHubRepoName.normalize("", login: "me"))
        XCTAssertNil(GitHubRepoName.normalize("a/b/c", login: "me"))
        XCTAssertNil(GitHubRepoName.normalize("me/lib rary", login: "me"))
        XCTAssertEqual(GitHubRepoName.httpsRemoteURL(for: "me/library"), "https://github.com/me/library.git")
        XCTAssertEqual(GitHubRepoName.webURL(for: "me/library")?.absoluteString, "https://github.com/me/library")
    }

    /// gh 换成一个假脚本：按参数回固定输出，不联网、不看登录
    func testRepositoryIsParsedAndMissingRepositoryIsNil() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "curator-gh-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appending(path: "gh")
        try """
        #!/bin/sh
        case "$3" in
          me/there) echo '{"nameWithOwner":"me/there","defaultBranchRef":{"name":"main"}}' ;;
          *) echo "Could not resolve to a Repository" 1>&2; exit 1 ;;
        esac
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let cli = GitHubCLI(executable: script.path)

        XCTAssertEqual(
            try await cli.repository(named: "me/there"),
            GitHubRepository(nameWithOwner: "me/there", defaultBranch: "main")
        )
        XCTAssertNil(try await cli.repository(named: "me/nowhere"))
    }
}
```
（实现时删掉第一段里那行标了「占位不用」的 `setAttributes`——它只是写计划时的笔误。）

- [ ] **Step 2: 实现**

`GitHubCLI.gh(_:checked:)`：`CommandSpec(executable:arguments:environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"], timeout:)`；超时抛 `.timedOut`；`checked` 且非 0 抛 `.failed(detail: failureDescription)`。`repository(named:)`：`repo view <repo> --json nameWithOwner,defaultBranchRef`，非 0 时 stderr 含 `connect` / `dial tcp` / `timeout` / `no such host` → 抛 `.failed`，否则 `nil`；成功用文件作用域的 `nonisolated private struct GitHubRepoPayload: Decodable`（`nameWithOwner`、`defaultBranchRef: { name }?`）解析。`createPrivateRepository` = `repo create <repo> --private`（空的，不初始化不推送）。`locate`：依次看 `<dir>/gh` 是否 `isExecutableFile`。`normalize`：去首尾空白；`https://github.com/<x>(.git)` 取 `<x>`；没有 `/` 就补 `login/`；再按 `^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$` 校验。

`LocalSyncToolchain`：
- `detectEnvironment()`：`SystemTools.hasGit` 否 → `.missingGit`；`ghExecutable == nil` → `.missingGitHubCLI`；`!isLoggedIn()` → `.notLoggedIn`；`loginName()` → `.ready(login:)`（取不到登录名按 `.notLoggedIn`）。
- `makeEngine(root:)`：身份 = `git.configValue("user.email")` 有值且 `configValue("user.name")` 有值 → `nil`（用本机 git 身份）；否则 `GitIdentity(name: login, email: "<id>+<login>@users.noreply.github.com")`。配置 = `.github(ghExecutable:identity:)`。
- `link(root:repository:branch:)`：`ensureIgnoreFile`；`inspect` 不是仓库 → `initialize(branch:)`；远端地址不是本仓库的 https 地址 → `replaceRemote`；`fetch()`；当前分支 != branch → `renameCurrentBranch`；然后 `makeEngine(root:).sync(branch:)`——结果 `.conflict` 原样留给界面（此时本地内容已提交、变基已中止）；`.failed` 抛 `SyncSetupError.tool(描述)`。
- `clone(root:repository:branch:)`：资料库目录必须为空（`GitHubSyncCenter.libraryIsEmpty(at:)` 同一判定，非空抛 `.tool("资料库目录不是空的")`）；克隆到 `root.parent/.curator-clone-<uuid>`；删掉 root 下空的 `_inbox` / `images`；把临时目录里每一项（含 `.git`）`moveItem` 进 root；删临时目录；`FileStore(root:).ensureLayout()`。
- `inspect(root:)` = `GitClient(root:).inspect()`。

---

### Task 5: 同步中心 `GitHubSyncCenter`

**Files:**
- Create: `Curator/Sync/GitHubSyncCenter.swift`
- Test: `CuratorTests/Sync/GitHubSyncCenterTests.swift`

**Interfaces:**
- Consumes: Task 3 / 4 的全部类型
- Produces:
  - `nonisolated struct SyncSettings: Sendable, Equatable { enabled: Bool; repository: String; branch: String; pullIntervalMinutes: Int }`；键 `sync.enabled` / `sync.repository` / `sync.branch` / `sync.pullIntervalMinutes`；`static let intervalChoices = [15, 30, 60, 120]`、`defaultInterval = 30`；`static func load(from: UserDefaults)`、`func save(to: UserDefaults)`、`isLinked`
  - `nonisolated enum SyncLinkState: Sendable, Equatable { unknown; checking; linked; unlinked(libraryIsEmpty: Bool, suggestedRepository: String?); broken(reason: String) }`
  - `nonisolated enum SyncTrigger: Sendable, Equatable { launch, timer, writeSettled, manual, quit }`
  - `nonisolated enum SyncPhase: Sendable, Equatable { idle; syncing(SyncTrigger); conflict([String]) }`
  - `nonisolated enum GitHubSyncStatus { static func line(phase:lastSyncDate:lastError:pendingChanges:timeText:) -> String }`
  - `@Observable @MainActor final class GitHubSyncCenter`，`init(defaults: UserDefaults = .standard, rootProvider: @escaping @MainActor () -> URL, toolchain: any SyncToolchain, sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }, now: @escaping @Sendable () -> Date = { .now() })`
    - 只读状态：`settings`、`environment`、`linkState`、`phase`、`lastSyncDate: Date?`、`lastError: String?`、`pendingChanges: Int`、`conflictPaused: Bool`、`isBusy: Bool`、`statusLine: String`、`repositoryWebURL: URL?`
    - `var onRemoteChanges: (@MainActor () -> Void)?`
    - `func start()`、`func checkEnvironment() async`、`func refreshStatus() async`
    - `func noteLocalWrite()`、`func timerFired() async`、`func syncAtLaunch() async`、`@discardableResult func performSync(trigger:) async -> SyncOutcome?`、`func syncBeforeQuit()`
    - `func setEnabled(_:)`、`func setPullInterval(minutes:)`、`func link(repository:) async throws`、`func clone(repository:) async throws`、`func createPrivateRepository(named:) async throws`、`func unlink()`
    - `nonisolated static func timerInterval(baseMinutes:consecutiveFailures:) -> TimeInterval`、`nonisolated static func libraryIsEmpty(at: URL) -> Bool`
    - 常量：`writeSettleDelay = 10`、`cooldown = 10`、`launchWaitLimit = 30`、`quitWaitLimit = 10`、`backoffCap = 3600`

- [ ] **Step 1: 写测试**

```swift
@testable import Curator
import XCTest

@MainActor
final class GitHubSyncCenterTests: XCTestCase {
    private var defaults: UserDefaults!
    private var root: URL!
    private var toolchain: FakeToolchain!
    private var clock: FakeClock!
    private var center: GitHubSyncCenter!

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: "curator-sync-tests-\(UUID().uuidString)")
        root = FileManager.default.temporaryDirectory
            .appending(path: "curator-sync-center-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        toolchain = FakeToolchain()
        clock = FakeClock()
        center = makeCenter()
        center.setEnabled(true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// 时钟与 sleep 都换成品：sleep 立刻返回并把假时钟往前拨
    private func makeCenter() -> GitHubSyncCenter {
        let clock = clock!
        let toolchain = toolchain!
        return GitHubSyncCenter(
            defaults: defaults,
            rootProvider: { root },
            toolchain: toolchain,
            sleep: { interval in clock.advance(interval) },
            now: { clock.now }
        )
    }

    private func linkCenter() async throws {
        toolchain.repositoryToReturn = GitHubRepository(nameWithOwner: "me/library", defaultBranch: "main")
        try await center.link(repository: "me/library")
    }

    // MARK: 设置

    func testSettingsRoundTripAndDefaults() {
        let fresh = SyncSettings.load(from: defaults)
        XCTAssertFalse(fresh.enabled)
        XCTAssertFalse(fresh.isLinked)
        XCTAssertEqual(fresh.pullIntervalMinutes, 30)
        var settings = SyncSettings(enabled: true, repository: "me/library", branch: "main", pullIntervalMinutes: 60)
        settings.save(to: defaults)
        XCTAssertEqual(SyncSettings.load(from: defaults), settings)
        settings.pullIntervalMinutes = 7
        settings.save(to: defaults)
        XCTAssertEqual(SyncSettings.load(from: defaults).pullIntervalMinutes, 30, "不在可选范围里的间隔回到默认")
    }

    func testTimerIntervalDoublesPerFailureUpToOneHour() {
        XCTAssertEqual(GitHubSyncCenter.timerInterval(baseMinutes: 30, consecutiveFailures: 0), 1800)
        XCTAssertEqual(GitHubSyncCenter.timerInterval(baseMinutes: 30, consecutiveFailures: 1), 3600)
        XCTAssertEqual(GitHubSyncCenter.timerInterval(baseMinutes: 30, consecutiveFailures: 4), 3600)
        XCTAssertEqual(GitHubSyncCenter.timerInterval(baseMinutes: 15, consecutiveFailures: 1), 1800)
    }

    func testLibraryIsEmptyIgnoresHiddenFilesAndEmptyFolders() throws {
        XCTAssertTrue(GitHubSyncCenter.libraryIsEmpty(at: root))
        try FileManager.default.createDirectory(at: root.appending(path: "_inbox"), withIntermediateDirectories: true)
        try "".write(to: root.appending(path: ".DS_Store"), atomically: true, encoding: .utf8)
        XCTAssertTrue(GitHubSyncCenter.libraryIsEmpty(at: root))
        try "x".write(to: root.appending(path: "_inbox/a.md"), atomically: true, encoding: .utf8)
        XCTAssertFalse(GitHubSyncCenter.libraryIsEmpty(at: root))
    }

    func testStatusLine() {
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""), "还没同步过")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: Date(timeIntervalSince1970: 0), lastError: nil, pendingChanges: 0, timeText: "12:03"), "已同步 · 12:03")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: nil, pendingChanges: 3, timeText: ""), "有 3 处改动待推送")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: "连 GitHub 超时", pendingChanges: 0, timeText: ""), "失败：连 GitHub 超时")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .conflict(["a.md"]), lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""), "有 1 个文件冲突，需要手工处理")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .syncing(.timer), lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""), "同步中…")
    }

    // MARK: 调度

    func testWritesInsideTheSettleWindowCollapseIntoOneSync() async throws {
        try await linkCenter()
        center.noteLocalWrite()
        center.noteLocalWrite()
        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        XCTAssertEqual(toolchain.engine.syncCount, 1)
        XCTAssertEqual(clock.sleepRequests.filter { $0 == 10 }.count, 3, "每次写入都重置 10 秒倒计时")
    }

    func testNothingHappensWhileDisabledOrUnlinkedOrNotReady() async throws {
        try await linkCenter()
        center.setEnabled(false)
        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        XCTAssertEqual(toolchain.engine.syncCount, 0)

        center.setEnabled(true)
        center.unlink()
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, 0)

        toolchain.environment = .missingGitHubCLI
        await center.checkEnvironment()
        try await linkCenter()
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, 0, "gh 没装就不跑")
    }

    func testPulledChangesTriggerReloadOnce() async throws {
        try await linkCenter()
        var reloads = 0
        center.onRemoteChanges = { reloads += 1 }
        toolchain.engine.nextOutcome = .pulled(changedFiles: 2)
        await center.timerFired()
        XCTAssertEqual(reloads, 1)
        toolchain.engine.nextOutcome = .upToDate
        await center.timerFired()
        XCTAssertEqual(reloads, 1, "没有远端改动就不重新读盘")
    }

    func testConflictPausesAutomaticSyncUntilManualSucceeds() async throws {
        try await linkCenter()
        toolchain.engine.nextOutcome = .conflict(["x.md"])
        await center.timerFired()
        XCTAssertEqual(center.phase, .conflict(["x.md"]))
        XCTAssertTrue(center.conflictPaused)

        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, 1, "冲突之后自动同步不再跑")

        toolchain.engine.nextOutcome = .upToDate
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(center.phase, .idle)
        XCTAssertFalse(center.conflictPaused)
        XCTAssertNil(center.lastError)
    }

    func testFailuresBackOffAndRecover() async throws {
        try await linkCenter()
        toolchain.engine.nextOutcome = .failed(.timedOut(command: "fetch"))
        await center.timerFired()
        XCTAssertEqual(center.lastError, "连 GitHub 超时")
        XCTAssertEqual(center.currentTimerInterval(), 3600)

        toolchain.engine.nextOutcome = .upToDate
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(center.currentTimerInterval(), 1800, "成功即恢复")
    }

    func testCooldownSkipsAutomaticRoundsRightAfterAnother() async throws {
        try await linkCenter()
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(toolchain.engine.syncCount, 1)
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, 1, "一轮结束后 10 秒内不起新一轮")
        clock.advance(11)
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, 2)
    }

    func testLaunchSyncWaitsButDoesNotBlockForever() async throws {
        try await linkCenter()
        toolchain.engine.nextOutcome = .upToDate
        await center.syncAtLaunch()
        XCTAssertEqual(toolchain.engine.syncCount, 1)

        toolchain.engine.hangSeconds = 100
        await center.syncAtLaunch()
        XCTAssertEqual(toolchain.engine.syncCount, 2, "超时也得先起这一轮")
        XCTAssertLessThan(clock.now.timeIntervalSince(clock.start), 60, "启动等待封顶 30 秒多一点")
    }

    // MARK: 接入

    func testLinkRecordsRepositoryAndBranchAndEnablesSync() async throws {
        toolchain.environment = .ready(login: "me")
        await center.checkEnvironment()
        try await linkCenter()
        XCTAssertEqual(center.settings.repository, "me/library")
        XCTAssertEqual(center.settings.branch, "main")
        XCTAssertTrue(center.settings.enabled)
        XCTAssertTrue(center.settings.isLinked)
        XCTAssertEqual(toolchain.linked.map(\.repository), ["me/library"])
    }

    func testLinkFailsWhenGhIsMissing() async {
        toolchain.environment = .missingGitHubCLI
        await center.checkEnvironment()
        do {
            try await center.link(repository: "me/library")
            XCTFail("gh 没装不该关联成功")
        } catch let error as SyncSetupError {
            XCTAssertEqual(error, .environmentUnavailable(.missingGitHubCLI))
        } catch {
            XCTFail("意料之外的错误：\(error)")
        }
    }

    func testUnlinkForgetsRepositoryButLeavesDirectoryAlone() async throws {
        try await linkCenter()
        center.unlink()
        XCTAssertFalse(center.settings.isLinked)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path()).count, 0)
    }
}
```

测试替身（放在同一个测试文件底部）：

```swift
private final class FakeEngine: LibrarySyncEngineProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var outcome: SyncOutcome = .upToDate
    private var delay: TimeInterval = 0
    var nextOutcome: SyncOutcome? { get { lock.lock(); defer { lock.unlock() }; return outcome } set { lock.lock(); outcome = newValue ?? .upToDate; lock.unlock() } }
    var hangSeconds: TimeInterval { get { lock.lock(); defer { lock.unlock() }; return delay } set { lock.lock(); delay = newValue; lock.unlock() } }
    var syncCount: Int { lock.lock(); defer { lock.unlock() }; count }

    func sync(branch: String) async -> SyncOutcome {
        lock.lock()
        count += 1
        let value = outcome
        let wait = delay
        lock.unlock()
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        return value
    }
}

private struct LinkedCall: Equatable { let root: URL; let repository: String; let branch: String }

private final class FakeToolchain: SyncToolchain, @unchecked Sendable {
    private let lock = NSLock()
    private var _environment: SyncEnvironment = .ready(login: "me")
    private var _sleepRequests: [TimeInterval] = []
    private var _linked: [LinkedCall] = []
    let engine = FakeEngine()
    var repositoryToReturn = GitHubRepository(nameWithOwner: "me/library", defaultBranch: "main")
    var state = GitRepositoryState(isRepository: true, currentBranch: "main", remoteURL: "https://github.com/me/library.git", dirtyPathCount: 0)

    var environment: SyncEnvironment { get { lock.lock(); defer { lock.unlock() }; return _environment } set { lock.lock(); _environment = newValue; lock.unlock() } }
    var sleepRequests: [TimeInterval] { lock.lock(); defer { lock.unlock() }; return _sleepRequests }
    var linked: [LinkedCall] { lock.lock(); defer { lock.unlock() }; return _linked }

    /// 等所有挂着的同步 / 倒计时任务跑完（给主线程让几拍）
    func waitForEngine() async throws {
        for _ in 0 ..< 20 { try await Task.sleep(for: .milliseconds(5)) }
    }

    func detectEnvironment() async -> SyncEnvironment { environment }
    func repository(named name: String, login: String) async throws -> GitHubRepository { repositoryToReturn }
    func createPrivateRepository(named name: String, login: String) async throws -> String { "me/\(name)" }
    func link(root: URL, repository: String, branch: String) async throws {
        lock.lock(); _linked.append(LinkedCall(root: root, repository: repository, branch: branch)); lock.unlock()
    }
    func clone(root: URL, repository: String, branch: String) async throws {}
    func inspect(root: URL) async throws -> GitRepositoryState { state }
    func makeEngine(root: URL) async throws -> any LibrarySyncEngineProtocol { engine }
}

/// 可拨的时钟：sleep 多久就往前拨多久
private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now = Date(timeIntervalSince1970: 1_800_000_000)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.lock(); defer { lock.unlock() }; return _now }
    func advance(_ interval: TimeInterval) { lock.lock(); _now = _now.addingTimeInterval(interval); lock.unlock() }
}
```

- [ ] **Step 2: 实现**

要点（细节以 Task 5 接口为准）：
- `canAutoSync` = `settings.enabled && environment == .ready && linkState == .linked && !conflictPaused`。
- `performSync(trigger:)`：正忙 → 记 `rerunRequested` 回 `nil`；`manual` / `quit` 以外要求 `canAutoSync`；`manual` / `quit` 以外还要过冷却（距上一轮结束不足 10 秒回 `nil`）；`settings.isLinked` 否则回 `nil`。顺序：置忙、`phase = .syncing(trigger)` → `toolchain.makeEngine(root:)` → `engine.sync(branch:)` → 收忙、记 `lastSyncFinishedAt` → `apply(outcome)` → 有 `rerunRequested` 就再起一个倒计时。
- `apply`：`.pulled` / `.pulledAndPushed` 清状态并调 `onRemoteChanges?()`；其余成功只清状态；`.conflict` → `phase = .conflict(files)`、`conflictPaused = true`、`lastError = "有 n 个文件冲突，需要手工处理"`；`.failed` → `consecutiveFailures += 1`、`lastError = 描述`、`phase = .idle`。
- `syncAtLaunch()`：`canAutoSync` 否直接回；否则起 `Task` 跑 `.launch`，用主线程小类 `SyncFlag` 记完成，`while !finished && now() - started < 30 { try? await sleep(0.25) }`。
- `syncBeforeQuit()`：要求已关联、环境就绪、开着自动同步、没停在冲突、且 `pendingChanges > 0 || lastError != nil`；起 `Task` 跑 `.quit`，主线程上 `RunLoop.current.run(mode: .default, before:)` 转最多 10 秒。
- `linkState(for:settings:libraryIsEmpty:)`：不是仓库或没有远端 → `.unlinked(libraryIsEmpty:, suggestedRepository: 从远端地址解析出的 拥者/仓库名)`；是仓库且远端是 GitHub 地址、设置里的仓库与之相同 → 分支也相同才 `.linked`，否则 `.broken("当前分支是 X，不是 Y")`；设置没关联但目录已是别的仓库的克隆 → `.unlinked(libraryIsEmpty: false, suggestedRepository: …)`。
- `statusLine` 经 `GitHubSyncStatus.line`：同步中… → 冲突 → 失败：… → 有 n 处改动待推送 → 已同步 · 时间 → 还没同步过。

---

### Task 6: 接进 App（写盘通知、启动顺序、注入）

**Files:**
- Modify: `Curator/Wiki/WikiLibrary.swift`、`Curator/App/CuratorApp.swift`、`Curator/Views/Wiki/WikiSceneView.swift`、`Curator/Views/SettingsView.swift`、`Curator/Views/SettingsPanes.swift`
- Test: `CuratorTests/WikiLibraryWritePathTests.swift`（追加一个用例）

- [ ] **Step 1: 写测试**（追加到 `WikiLibraryWritePathTests`）

```swift
    /// GitHub 同步靠这个通知起倒计时：每个动到资料库文件的写路径都要报；只动待确认清单的不报
    func testWritePathsNotifySyncObserver() throws {
        var writes = 0
        library.onWrite = { writes += 1 }
        let created = try makeItem()
        XCTAssertEqual(writes, 1)
        _ = try library.toggleStar(id: created.id)
        _ = try library.move(id: created.id, toDirectory: "开发")
        XCTAssertEqual(writes, 3)
        try library.proposeMove(id: created.id, destDir: "应用", reason: "x")
        XCTAssertEqual(writes, 3, "待确认清单不在资料库里，不算写入")
        _ = try library.writePage(slug: "page", title: "页", summary: "", body: "正文")
        try library.deletePage(slug: "page")
        try library.delete(id: created.id)
        XCTAssertEqual(writes, 6)
    }
```

- [ ] **Step 2: 改代码**

`WikiLibrary`：
```swift
    /// 刚写过资料库文件（GitHub 同步据此起倒计时）。默认 nil；待确认清单在库外，不算写入
    var onWrite: (@MainActor () -> Void)?

    private func noteWrite() {
        onWrite?()
    }
```
在 `create`、`update`（`toggleStar` / `patch` / `setStatus` 都经它）、`move`、`delete`、`writePage`、`deletePage` 的落盘成功之后各调一次 `noteWrite()`。

`CuratorApp`：加 `@State private var syncCenter: GitHubSyncCenter`；`init` 里
```swift
        let syncCenter = GitHubSyncCenter(rootProvider: { library.root })
        _syncCenter = State(initialValue: syncCenter)
        library.onWrite = { [weak syncCenter] in syncCenter?.noteLocalWrite() }
        syncCenter.onRemoteChanges = { [weak library] in library?.refresh() }
        // 测试宿主与 --curator-* 启动不探测环境、不起定时器（同热键 / 端口的口径）
        if !Self.isTestLaunch { syncCenter.start() }
```
`willTerminate` 的捕获列表加 `weak syncCenter`，块内加 `syncCenter?.syncBeforeQuit()`。主窗口与 `Settings` 各加一行 `.environment(syncCenter)`。

`WikiSceneView`：加 `@Environment(GitHubSyncCenter.self) private var syncCenter`；启动任务里 150ms 之后、`library.refresh()` 之前插 `await syncCenter.syncAtLaunch()`（注释：规范 §4.5——第一次读盘之前先同步，最多等 30 秒，超时或失败照常读盘）。

`SettingsView`：`SettingsPane` 加 `case githubSync`（排在 `library` 后）：标题「GitHub 同步」、图标 `"arrow.triangle.2.circlepath"`、tint `Design.Palette.scopeStarred` 之类已有的目录色；`detail` 加 `case .githubSync: GitHubSyncSettingsPane()`。

`SettingsPanes.swift`：`private struct SettingsFooter` → `struct SettingsFooter`。

---

### Task 7: 设置面板 `GitHubSyncSettingsPane`

**Files:**
- Create: `Curator/Views/GitHubSyncSettingsPane.swift`

**Consumes:** Task 4 的 `GitHubCLI` / `SyncEnvironment` / `SyncSetupError` / `GitHubRepoName`、Task 5 的 `GitHubSyncCenter` / `SyncSettings`、`SettingsFooter`、`Design.Palette.danger`、`Design.Font.settingsCommand`、`Design.Spacing.sm`

- [ ] **Step: 实现**（`Form { … }.formStyle(.grouped)`，按环境只出该出的分组）

- 环境：`.missingGit` → 一段说明「需要 Xcode 命令行工具（git）」+ 命令 `xcode-select --install`；`.missingGitHubCLI` → 「同步需要 GitHub CLI（gh），安装后重新打开设置即可使用。」+ 命令 `brew install gh`。两者都带「拷贝命令」「查看安装方法…」（gh 的打开 `GitHubCLI.installPage`），说明字用 `Design.Palette.danger`。`.notLoggedIn` → 「GitHub 登录：未登录」+ 命令 `gh auth login` + 拷贝，底注说明在终端登录后回来即可。`.unknown` → `ProgressView("正在检查…")`。`.ready` → 下面的分组。
- 未关联（`linkState` 是 `.unlinked` 或 `.broken`）：`LabeledContent("仓库") { TextField("拥有者/仓库名", text: $repositoryInput).textFieldStyle(.roundedBorder).frame(maxWidth: 280) }`；资料库是空的出「从仓库克隆」，否则出「关联这个仓库」「新建私有仓库」；三个按钮都走同一个 `runSetup`（置忙、清错、`try await` 对应方法、失败把 `SyncSetupError` 翻成一句中文写进 `setupError` 用红色显示）；`.broken` 多一行原因。`onAppear` 把输入框预填成 `suggestedRepository`。
- 已关联（`.linked`）：开关「自动同步」；只读行「仓库」（`Link` 到 `repositoryWebURL`）与「分支」；`Picker("拉取间隔")` 菜单式，选项 `"\(minutes) 分钟"`；底注：「启动时先拉取再读库，之后按这个间隔拉取；App 每次写完资料库 10 秒后自动提交并推送。」
- 状态：`LabeledContent("状态")`——`phase` 是 `.syncing` 出小转圈 +「同步中…」，否则出 `sync.statusLine`，`lastError != nil` 时字用 `Design.Palette.danger`；`.conflict(files)` 再列出文件（等宽、单行、中间省略）与「在终端打开」（`NSWorkspace.shared.open([library.root], withApplicationAt: Terminal.app 的路径, configuration: .init())`）；右下「立即同步」，`sync.isBusy` 时禁用。
- 末尾：小字按钮「解除关联」（`role: .destructive`，调 `sync.unlink()`），底注：「只清掉这里记的仓库与分支并关掉自动同步；.git、远端、文件都不动。」
- `accessibilityIdentifier`：`settings-sync-repository-field` / `settings-sync-clone` / `settings-sync-link` / `settings-sync-create` / `settings-sync-enabled` / `settings-sync-interval` / `settings-sync-now` / `settings-sync-unlink` / `settings-sync-copy-install`。

---

### Task 8: 收口——生成工程、格式、全量流水线

**Files:** 全部

- [ ] **Step 1:** `xcodegen generate`（新增了 10 个文件）。
- [ ] **Step 2:** `swiftformat Curator CuratorTests`（修复模式）。
- [ ] **Step 3:** `./build.sh`（后台跑，外层套 45 分钟总时限）。预期门 C / D / A / A′ / A″ / B 全绿、装进 `/Applications`、冒烟打印统计。
- [ ] **Step 4:** 失败就修到绿——编译错误先看 `.build/gate-xcodebuild-test.log`，格式看 `.build/gate-swiftformat.log`，静态检查看 `.build/gate-swiftlint.log`。
- [ ] **Step 5:** 向用户报告：哪些是自动验证过的（门 A 的单测）、哪些要眼验（面板观感、真 gh 登录态、两台机器实际同步）。

## Self-Review

- 规范覆盖：一轮同步（Task 3）✓ 触发五种 + 冷却 + 退避（Task 5）✓ 同步范围与 `.gitignore`（Task 3 `ensureIgnoreFile`、Task 4 `link`）✓ 冲突（Task 3 + Task 5 暂停自动同步 + Task 7 终端入口）✓ 失败与时限（Task 1 / 2 / 5）✓ 前提与 gh 缺失提示（Task 4 / 7）✓ 首次接入三情形（Task 4 / 5 / 7）✓ 设置面板（Task 7）✓ 已知边界不做 ✓ 不做清单不碰 ✓ 文档已在规范补丁里。
- 类型一致性：`SyncOutcome` / `SyncFailure` / `GitClient` / `SyncToolchain` / `GitHubSyncCenter` 的签名在 Task 3–7 间一致；测试里用到的 `center.phase` 可写（`link` 之后测试复位）→ 实现里 `phase` 用 `private(set)`，测试改走 `performSync` 或把 `linkCenter()` 里的复位去掉、改由断言 `phase == .idle`。
- 测试纪律：没有任何单独跑测试的步骤；验证只在 Task 8。
