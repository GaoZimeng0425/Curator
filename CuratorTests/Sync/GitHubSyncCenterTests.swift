@testable import Curator
import XCTest

// MARK: - GitHub 同步中心：调度逻辑（倒计时 / 冷却 / 退避 / 冲突暂停 / 启动等待）

//
// 外部世界换成 FakeToolchain + FakeEngine，时钟与 sleep 换成可拨的 FakeClock——不起子进程、不联网。

@MainActor
final class GitHubSyncCenterTests: XCTestCase {
    private var defaults: UserDefaults!
    private var root: URL!
    private var toolchain: FakeToolchain!
    private var clock: FakeClock!
    private var center: GitHubSyncCenter!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "curator-sync-tests-\(UUID().uuidString)")
        root = FileManager.default.temporaryDirectory
            .appending(path: "curator-sync-center-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        toolchain = FakeToolchain()
        clock = FakeClock()
        center = makeCenter()
        await center.checkEnvironment()
        center.setEnabled(true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// sleep 立刻返回并把假时钟往前拨；now 读假时钟
    private func makeCenter() -> GitHubSyncCenter {
        let toolchain = toolchain!
        let clock = clock!
        let root = root!
        return GitHubSyncCenter(
            defaults: defaults,
            rootProvider: { root },
            toolchain: toolchain,
            sleep: { interval in
                clock.advance(interval)
                // 真让出主线程：等待循环每转一圈，挂着的同步任务才有机会往前走
                await Task.yield()
            },
            now: { clock.now }
        )
    }

    /// 关联到一个假仓库。关联本身会跑一轮同步并进入冷却——拨过冷却，返回那时的同步次数供比增量
    private func linkCenter() async throws -> Int {
        toolchain.repositoryToReturn = GitHubRepository(nameWithOwner: "me/library", defaultBranch: "main")
        try await center.link(repository: "me/library")
        XCTAssertEqual(center.linkState, .linked)
        clock.advance(GitHubSyncCenter.cooldown + 1)
        return toolchain.engine.syncCount
    }

    // MARK: 设置

    func testSettingsRoundTripAndDefaults() throws {
        let isolated = try XCTUnwrap(UserDefaults(suiteName: "curator-sync-settings-\(UUID().uuidString)"))
        let fresh = SyncSettings.load(from: isolated)
        XCTAssertFalse(fresh.enabled)
        XCTAssertFalse(fresh.isLinked)
        XCTAssertEqual(fresh.pullIntervalMinutes, 30)

        var settings = SyncSettings(enabled: true, repository: "me/library", branch: "main", pullIntervalMinutes: 60)
        settings.save(to: isolated)
        XCTAssertEqual(SyncSettings.load(from: isolated), settings)

        settings.pullIntervalMinutes = 7
        settings.save(to: isolated)
        XCTAssertEqual(SyncSettings.load(from: isolated).pullIntervalMinutes, 30, "不在可选范围里的间隔回到默认")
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
        try FileManager.default.createDirectory(at: root.appending(path: ".git"), withIntermediateDirectories: true)
        try "".write(to: root.appending(path: ".DS_Store"), atomically: true, encoding: .utf8)
        XCTAssertTrue(GitHubSyncCenter.libraryIsEmpty(at: root))
        try "x".write(to: root.appending(path: "_inbox/a.md"), atomically: true, encoding: .utf8)
        XCTAssertFalse(GitHubSyncCenter.libraryIsEmpty(at: root))
    }

    func testStatusLine() {
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""), "还没同步过")
        XCTAssertEqual(
            GitHubSyncStatus.line(phase: .idle, lastSyncDate: Date(timeIntervalSince1970: 0), lastError: nil, pendingChanges: 0, timeText: "12:03"),
            "已同步 · 12:03"
        )
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: nil, pendingChanges: 3, timeText: ""), "有 3 处改动待推送")
        XCTAssertEqual(GitHubSyncStatus.line(phase: .idle, lastSyncDate: nil, lastError: "连 GitHub 超时", pendingChanges: 0, timeText: ""), "失败：连 GitHub 超时")
        XCTAssertEqual(
            GitHubSyncStatus.line(phase: .conflict(["a.md"]), lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""),
            "有 1 个文件冲突，需要手工处理"
        )
        XCTAssertEqual(GitHubSyncStatus.line(phase: .syncing(.timer), lastSyncDate: nil, lastError: nil, pendingChanges: 0, timeText: ""), "同步中…")
    }

    func testLinkStateDerivation() {
        let settings = SyncSettings(enabled: true, repository: "me/library", branch: "main", pullIntervalMinutes: 30)
        let linked = GitRepositoryState(isRepository: true, currentBranch: "main", remoteURL: "https://github.com/me/library.git")
        XCTAssertEqual(GitHubSyncCenter.linkState(for: linked, settings: settings, libraryIsEmpty: false), .linked)

        let elsewhere = GitRepositoryState(isRepository: true, currentBranch: "master", remoteURL: "https://github.com/other/repo.git")
        XCTAssertEqual(
            GitHubSyncCenter.linkState(for: elsewhere, settings: settings, libraryIsEmpty: false),
            .broken(reason: "这个目录关联的是另一个仓库 other/repo")
        )

        let wrongBranch = GitRepositoryState(isRepository: true, currentBranch: "dev", remoteURL: "https://github.com/me/library.git")
        XCTAssertEqual(
            GitHubSyncCenter.linkState(for: wrongBranch, settings: settings, libraryIsEmpty: false),
            .broken(reason: "当前分支是 dev，不是 main")
        )

        let unlinkedSettings = SyncSettings(enabled: false, repository: "", branch: "", pullIntervalMinutes: 30)
        XCTAssertEqual(
            GitHubSyncCenter.linkState(for: linked, settings: unlinkedSettings, libraryIsEmpty: false),
            .unlinked(libraryIsEmpty: false, suggestedRepository: "me/library"),
            "目录已是某个仓库的克隆但设置里没记：算未关联，并把仓库名给输入框预填"
        )
        XCTAssertEqual(
            GitHubSyncCenter.linkState(for: GitRepositoryState(), settings: settings, libraryIsEmpty: true),
            .unlinked(libraryIsEmpty: true, suggestedRepository: nil)
        )
    }

    // MARK: 调度

    func testWritesInsideTheSettleWindowCollapseIntoOneSync() async throws {
        let before = try await linkCenter()
        center.noteLocalWrite()
        center.noteLocalWrite()
        center.noteLocalWrite()
        try await toolchain.waitForEngine()

        XCTAssertEqual(toolchain.engine.syncCount - before, 1, "停手前连续写入只跑一轮")
        let settleDelays = clock.sleepRequests.filter { $0 == GitHubSyncCenter.writeSettleDelay }.count
        XCTAssertEqual(settleDelays, 3, "每次写入都重置 10 秒倒计时")
    }

    func testNothingHappensWhileDisabledOrUnlinked() async throws {
        let before = try await linkCenter()

        center.setEnabled(false)
        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        XCTAssertEqual(toolchain.engine.syncCount, before, "关着自动同步就不跑")

        center.setEnabled(true)
        center.unlink()
        await center.timerFired()
        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        XCTAssertEqual(toolchain.engine.syncCount, before, "没关联仓库就不跑")
    }

    func testMissingGhStopsAutomaticSync() async throws {
        let before = try await linkCenter()
        toolchain.environment = .missingGitHubCLI
        await center.checkEnvironment()

        XCTAssertEqual(center.environment, .missingGitHubCLI)
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount, before, "gh 没装就不跑")
    }

    func testPulledChangesTriggerReloadOnce() async throws {
        _ = try await linkCenter()
        let reloads = Counter()
        center.onRemoteChanges = { reloads.value += 1 }

        toolchain.engine.nextOutcome = .pulled(changedFiles: 2)
        await center.timerFired()
        XCTAssertEqual(reloads.value, 1)

        toolchain.engine.nextOutcome = .upToDate
        clock.advance(GitHubSyncCenter.cooldown + 1)
        await center.timerFired()
        XCTAssertEqual(reloads.value, 1, "没有远端改动就不重新读盘")
    }

    func testConflictPausesAutomaticSyncUntilManualSucceeds() async throws {
        let before = try await linkCenter()
        toolchain.engine.nextOutcome = .conflict(["x.md"])
        await center.timerFired()
        XCTAssertEqual(center.phase, .conflict(["x.md"]))
        XCTAssertTrue(center.conflictPaused)
        XCTAssertEqual(center.lastError, "有 1 个文件冲突，需要手工处理")

        center.noteLocalWrite()
        try await toolchain.waitForEngine()
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount - before, 1, "冲突之后自动同步不再跑")

        toolchain.engine.nextOutcome = .upToDate
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(center.phase, .idle)
        XCTAssertFalse(center.conflictPaused)
        XCTAssertNil(center.lastError)
    }

    func testFailuresBackOffAndRecover() async throws {
        _ = try await linkCenter()
        toolchain.engine.nextOutcome = .failed(.timedOut(command: "fetch"))
        await center.timerFired()
        XCTAssertEqual(center.lastError, "连 GitHub 超时")
        XCTAssertEqual(center.currentTimerInterval(), 3600)

        toolchain.engine.nextOutcome = .upToDate
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(center.currentTimerInterval(), 1800, "成功即恢复")
    }

    func testCooldownSkipsAutomaticRoundsRightAfterAnother() async throws {
        let before = try await linkCenter()
        _ = await center.performSync(trigger: .manual)
        XCTAssertEqual(toolchain.engine.syncCount - before, 1)

        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount - before, 1, "一轮结束后 10 秒内不起新一轮")

        clock.advance(GitHubSyncCenter.cooldown + 1)
        await center.timerFired()
        XCTAssertEqual(toolchain.engine.syncCount - before, 2)
    }

    func testLaunchSyncWaitsButDoesNotBlockForever() async throws {
        let before = try await linkCenter()
        toolchain.engine.nextOutcome = .upToDate
        await center.syncAtLaunch()
        XCTAssertEqual(toolchain.engine.syncCount - before, 1, "启动先跑一轮")

        clock.advance(GitHubSyncCenter.cooldown + 1)
        toolchain.engine.hangSeconds = 3
        let started = clock.now
        await center.syncAtLaunch()
        XCTAssertEqual(toolchain.engine.syncCount - before, 2, "慢也得先起这一轮")
        let waited = clock.now.timeIntervalSince(started)
        XCTAssertGreaterThanOrEqual(waited, GitHubSyncCenter.launchWaitLimit, "等到上限")
        XCTAssertLessThan(waited, GitHubSyncCenter.launchWaitLimit + 2, "等到上限就放行，不挡读盘")
    }

    func testLaunchSyncDoesNothingWhileUnlinked() async {
        await center.syncAtLaunch()
        XCTAssertEqual(toolchain.engine.syncCount, 0)
    }

    // MARK: 接入

    func testSuggestedRepositoryPrefersCloneRemoteThenConventionalName() async {
        XCTAssertEqual(center.suggestedRepository, "me/curator-library", "目录不是仓库、也没关联过：默认「登录名/curator-library」")

        toolchain.state = GitRepositoryState(isRepository: true, currentBranch: "main", remoteURL: "https://github.com/me/other.git")
        await center.refreshStatus()
        XCTAssertEqual(center.suggestedRepository, "me/other", "目录已经是某个仓库的克隆：填它的远端")
    }

    /// 设置 › 资料库里换了目录：关联状态按新目录重看，上一个目录的失败状态不带过来
    func testRootChangeRechecksLinkStateAndDropsOldFailures() async throws {
        _ = try await linkCenter()
        toolchain.engine.nextOutcome = .failed(.notLinked)
        await center.performSync(trigger: .manual)
        XCTAssertNotNil(center.lastError)

        toolchain.state = GitRepositoryState()
        await center.rootDidChange()
        await center.refreshStatus()

        XCTAssertEqual(center.linkState, .unlinked(libraryIsEmpty: true, suggestedRepository: nil), "按新目录重看")
        XCTAssertNil(center.lastError, "上一个目录的失败状态不带过来")
    }

    /// 变基做到一半（上一轮同步被打断）：HEAD 游离，但目录仍然关联着——自动同步照常，下一轮开头会先退回
    func testInterruptedRebaseStillCountsAsLinked() {
        let settings = SyncSettings(enabled: true, repository: "me/library", branch: "main", pullIntervalMinutes: 30)
        let state = GitRepositoryState(
            isRepository: true,
            currentBranch: nil,
            remoteURL: "https://github.com/me/library.git",
            isRebaseInProgress: true
        )
        XCTAssertEqual(GitHubSyncCenter.linkState(for: state, settings: settings, libraryIsEmpty: false), .linked)
    }

    func testLinkRecordsRepositoryAndBranchAndEnablesSync() async throws {
        XCTAssertEqual(center.environment, .ready(login: "me"))
        XCTAssertEqual(center.linkState, .unlinked(libraryIsEmpty: true, suggestedRepository: nil), "探测完就看目录：不是仓库、且是空的")
        XCTAssertTrue(center.isLibraryEmpty)

        try await center.link(repository: "me/library")
        XCTAssertEqual(center.settings.repository, "me/library")
        XCTAssertEqual(center.settings.branch, "main")
        XCTAssertTrue(center.settings.enabled)
        XCTAssertTrue(center.settings.isLinked)
        XCTAssertEqual(toolchain.linked.map(\.repository), ["me/library"])
        XCTAssertEqual(toolchain.linked.map(\.branch), ["main"])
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
        XCTAssertEqual(toolchain.linked, [])
    }

    func testCloneAndCreatePrivateRepositoryAreWired() async throws {
        try await center.clone(repository: "me/library")
        XCTAssertEqual(toolchain.cloned.map(\.repository), ["me/library"])
        XCTAssertEqual(center.settings.repository, "me/library")

        clock.advance(GitHubSyncCenter.cooldown + 1)
        try await center.createPrivateRepository(named: "my-notes")
        XCTAssertEqual(toolchain.created, ["my-notes"])
        XCTAssertEqual(center.settings.repository, "me/my-notes")
        XCTAssertEqual(center.settings.branch, "main")
    }

    func testUnlinkForgetsRepositoryButLeavesDirectoryAlone() async throws {
        try await linkCenter()
        center.unlink()

        XCTAssertFalse(center.settings.isLinked)
        XCTAssertFalse(center.settings.enabled)
        XCTAssertFalse(SyncSettings.load(from: defaults).isLinked, "设置也清掉")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path()).count, 0, "目录里的东西不动")
    }
}

// MARK: - 测试替身

@MainActor
private final class Counter {
    var value = 0
}

private final class FakeEngine: LibrarySyncEngineProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var outcome: SyncOutcome = .upToDate
    private var delay: TimeInterval = 0

    var syncCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    var nextOutcome: SyncOutcome {
        get {
            lock.lock()
            defer { lock.unlock() }
            return outcome
        }
        set {
            lock.lock()
            outcome = newValue
            lock.unlock()
        }
    }

    /// 让 sync 真的睡这么久（模拟慢网络）
    var hangSeconds: TimeInterval {
        get {
            lock.lock()
            defer { lock.unlock() }
            return delay
        }
        set {
            lock.lock()
            delay = newValue
            lock.unlock()
        }
    }

    func sync(branch: String) async -> SyncOutcome {
        // 异步函数里不能直接拿锁：取号与取结局放在同步的小函数里
        let (value, wait) = takeOutcome()
        if wait > 0 {
            try? await Task.sleep(for: .seconds(wait))
        }
        return value
    }

    private func takeOutcome() -> (outcome: SyncOutcome, delay: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return (outcome, delay)
    }
}

private struct LinkedCall: Equatable {
    let root: URL
    let repository: String
    let branch: String
}

private final class FakeToolchain: SyncToolchain, @unchecked Sendable {
    private let lock = NSLock()
    private var currentEnvironment: SyncEnvironment = .ready(login: "me")
    private var linkedCalls: [LinkedCall] = []
    private var cloneCalls: [LinkedCall] = []
    private var createdNames: [String] = []

    let engine = FakeEngine()
    var repositoryToReturn = GitHubRepository(nameWithOwner: "me/library", defaultBranch: "main")
    /// 目录「看起来」是什么仓库状态
    var state = GitRepositoryState()

    var environment: SyncEnvironment {
        get {
            lock.lock()
            defer { lock.unlock() }
            return currentEnvironment
        }
        set {
            lock.lock()
            currentEnvironment = newValue
            lock.unlock()
        }
    }

    var linked: [LinkedCall] {
        lock.lock()
        defer { lock.unlock() }
        return linkedCalls
    }

    var cloned: [LinkedCall] {
        lock.lock()
        defer { lock.unlock() }
        return cloneCalls
    }

    var created: [String] {
        lock.lock()
        defer { lock.unlock() }
        return createdNames
    }

    /// 等挂着的倒计时 / 同步任务跑完（给主线程让几拍）
    func waitForEngine() async throws {
        for _ in 0 ..< 40 {
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    func detectEnvironment() async -> SyncEnvironment {
        environment
    }

    func repository(named name: String, login: String) async throws -> GitHubRepository {
        repositoryToReturn
    }

    func createPrivateRepository(named name: String, login: String) async throws -> String {
        locked { createdNames.append(name) }
        return "\(login)/\(name)"
    }

    func link(root: URL, repository: String, branch: String) async throws {
        locked {
            linkedCalls.append(LinkedCall(root: root, repository: repository, branch: branch))
            state = GitRepositoryState(isRepository: true, currentBranch: branch, remoteURL: "https://github.com/\(repository).git")
        }
    }

    func clone(root: URL, repository: String, branch: String) async throws {
        locked { cloneCalls.append(LinkedCall(root: root, repository: repository, branch: branch)) }
        try await link(root: root, repository: repository, branch: branch)
    }

    func inspect(root: URL) async throws -> GitRepositoryState {
        locked { state }
    }

    /// 异步函数里不能直接拿锁：带锁的读写都经这个同步的小函数
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    func makeEngine(root: URL) async throws -> any LibrarySyncEngineProtocol {
        engine
    }
}

/// 可拨的时钟：sleep 多久就往前拨多久，并记下每次 sleep 的时长
private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    private var requests: [TimeInterval] = []

    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    var sleepRequests: [TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    func advance(_ interval: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(interval)
        requests.append(interval)
        lock.unlock()
    }
}
