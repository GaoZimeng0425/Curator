@testable import Curator
import XCTest

// MARK: - GitHub 同步的编排（开关 / 防抖 / 重试 / 状态；仓库与接口都是假的，不出网、不跑 git）

//
// 2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」「可以, 来源快照我也想保存」。这里验编排的口径：
// 打开开关 = 接仓库（查账号 → 名下没有同名的就建私有的 → init、origin、接历史）→ 立刻推第一次；
// 来源快照的副本先进库根；改动防抖成一轮；推不成重试，被拒不重试也不覆盖；关掉即停。
// 接口样本在 Fixtures/GitHubSync/（真实返回）；git 那一层由 FakeGitRepo 顶替——真 git 的行为在 LibraryGitRepoTests。

/// 假仓库：按次序记下每一步。可以让某一步的下一次调用失败、或每一步都失败；推送 / 暂存时可以顺带做一件事
actor FakeGitRepo: LibraryGitReposing {
    private(set) var calls: [String] = []
    /// 下一次碰到这一步就抛这个错（抛过即清）
    var failOnce: (step: String, error: any Error)?
    /// 每次碰到这一步都抛
    var failAlways: (step: String, error: any Error)?
    /// 下一次推送时顺带做的事（只做一次）
    var duringNextPush: (@MainActor @Sendable () -> Void)?
    /// 每次暂存前顺带做的事
    var onStageAll: (@MainActor @Sendable () -> Void)?

    private let initializedAtStart: Bool
    private var remote: String?
    private var commits = 0

    init(initialized: Bool = false, remote: String? = nil) {
        initializedAtStart = initialized
        self.remote = remote
    }

    func reset() {
        calls = []
    }

    /// 某一步被调了几次（步骤名后可以带参数，如 push:main）
    func count(of step: String) -> Int {
        calls.filter { $0 == step || $0.hasPrefix(step + ":") }.count
    }

    private func note(_ step: String, _ detail: String = "") throws {
        calls.append(detail.isEmpty ? step : "\(step):\(detail)")
        if let failOnce, failOnce.step == step {
            self.failOnce = nil
            throw failOnce.error
        }
        if let failAlways, failAlways.step == step {
            throw failAlways.error
        }
    }

    func isInitialized() async throws -> Bool {
        try note("isInitialized", "\(initializedAtStart)")
        return initializedAtStart
    }

    func initialize(branch: String) async throws {
        try note("initialize", branch)
    }

    func remoteURL() async throws -> String? {
        try note("remoteURL", remote ?? "nil")
        return remote
    }

    func setRemote(url: String) async throws {
        try note("setRemote", url)
        remote = url
    }

    func hasCommits() async throws -> Bool {
        try note("hasCommits", "\(commits > 0)")
        return commits > 0
    }

    func adoptRemoteHistory(branch: String) async throws {
        try note("adopt", branch)
        commits += 1
    }

    func stageAll() async throws {
        try note("stageAll")
        await onStageAll?()
    }

    func commit(message: String) async throws -> Bool {
        try note("commit", message)
        commits += 1
        return true
    }

    func push(branch: String) async throws {
        try note("push", branch)
        let hook = duringNextPush
        duringNextPush = nil
        await hook?()
    }
}

@MainActor
private final class ClockBox {
    var now = Date(timeIntervalSince1970: 1_797_000_000)
}

@MainActor
private final class SeenBox {
    var copyExistedWhenStaging: Bool?
}

/// 不出网的 B 站传输：来源浏览器只要 Dia 这一路，B 站不该被问到
@MainActor
private final class OfflineBilibiliTransport: BilibiliTransport {
    func get(_ path: String, query: [String: String]) async throws -> Data {
        throw GitHubStarsError.api(message: "测试不该访问 B 站接口：\(path)")
    }
}

@MainActor
private final class OfflineGitHubTransport: GitHubTransport {
    func graphql(_ query: String, variables: [String: String], token: String) async throws -> Data {
        throw GitHubStarsError.api(message: "测试不该访问 GitHub 星标接口")
    }
}

@MainActor
final class GitHubMirrorTests: XCTestCase {
    private static let origin = "https://github.com/GaoZimeng0425/curator-library.git"

    private var scratch: URL!
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var repo: FakeGitRepo!
    private var transport: GitHubRESTTransportStub!
    /// 「现在」由用例拨动
    private let clock = ClockBox()

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appending(path: "github-mirror-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = scratch.appending(path: "library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "GitHubMirrorTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = FakeGitRepo()
        transport = GitHubRESTTransportStub()
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: scratch)
    }

    // MARK: 打开开关

    func testEnablingCreatesAPrivateRepositoryAndPushesOnce() async throws {
        try replayFreshRepository()
        let mirror = makeMirror()

        await mirror.setEnabled(true)

        XCTAssertTrue(mirror.isEnabled)
        XCTAssertTrue(mirror.isSwitchedOn)
        XCTAssertEqual(mirror.phase, .idle)
        XCTAssertEqual(mirror.identity, GitHubMirror.Identity(login: "GaoZimeng0425", id: 16_776_282))
        XCTAssertEqual(mirror.branch, "main")
        XCTAssertEqual(mirror.lastSyncedAt, clock.now)
        XCTAssertNil(mirror.lastError)
        XCTAssertEqual(mirror.repositoryLabel, "GaoZimeng0425/curator-library")
        XCTAssertEqual(mirror.repositoryURL?.absoluteString, "https://github.com/GaoZimeng0425/curator-library")
        XCTAssertTrue(defaults.bool(forKey: GitHubMirror.enabledKey))

        XCTAssertEqual(transport.requests.map(\.path), ["user", "repos/GaoZimeng0425/curator-library", "user/repos"])
        let calls = await repo.calls
        XCTAssertEqual(calls, [
            "remoteURL:nil",
            "isInitialized:false",
            "initialize:main",
            "remoteURL:nil",
            "setRemote:\(Self.origin)",
            "stageAll",
            "commit:Curator 同步 \(GitHubMirror.timestamp(clock.now))",
            "hasCommits:true",
            "push:main",
        ])
    }

    /// 名下已有同名的私有仓库（换过库目录、删过 .git、重装过）：沿用，接上它的历史，不再建
    func testEnablingOnAnExistingRepositoryAdoptsItsHistoryAndCreatesNothing() async throws {
        try replayExistingRepository()
        let mirror = makeMirror()

        await mirror.setEnabled(true)

        XCTAssertTrue(mirror.isEnabled)
        XCTAssertEqual(transport.requests.map(\.path), ["user", "repos/GaoZimeng0425/curator-library"], "已有同名仓库：不再建")
        let calls = await repo.calls
        XCTAssertEqual(calls, [
            "remoteURL:nil",
            "isInitialized:false",
            "initialize:main",
            "remoteURL:nil",
            "setRemote:\(Self.origin)",
            "hasCommits:false",
            "adopt:main",
            "stageAll",
            "commit:Curator 同步 \(GitHubMirror.timestamp(clock.now))",
            "hasCommits:true",
            "push:main",
        ])
    }

    func testAnExistingPublicRepositoryIsRefusedBeforeAnythingIsTouched() async throws {
        transport.replies = try [
            (200, GitHubSyncFixtures.data("user")),
            (200, GitHubSyncFixtures.data("repo-public")),
        ]
        let mirror = makeMirror()

        await mirror.setEnabled(true)

        XCTAssertFalse(mirror.isEnabled)
        XCTAssertFalse(mirror.isSwitchedOn, "开关弹回关")
        XCTAssertEqual(mirror.phase, .failed)
        XCTAssertEqual(mirror.lastError, GitHubMirrorError.repositoryNotPrivate("GaoZimeng0425/WorkPanel").localizedDescription)
        XCTAssertEqual(transport.requests.map(\.path), ["user", "repos/GaoZimeng0425/curator-library"], "不建、也不多问")
        let calls = await repo.calls
        XCTAssertTrue(calls.isEmpty, "库目录一步都没动")
    }

    func testMissingLoginLeavesTheSwitchOffWithTheReason() async {
        let mirror = makeMirror(token: nil)

        await mirror.setEnabled(true)

        XCTAssertFalse(mirror.isEnabled)
        XCTAssertEqual(mirror.phase, .failed)
        XCTAssertEqual(mirror.lastError, "还没有登录 GitHub：在终端运行 gh auth login 后再同步")
        XCTAssertTrue(transport.requests.isEmpty, "没登录就不该去问接口")
        let calls = await repo.calls
        XCTAssertTrue(calls.isEmpty, "也没碰库目录")
    }

    func testAnExpiredTokenIsReportedAsNotLoggedIn() async throws {
        transport.replies = try [(401, GitHubSyncFixtures.data("unauthorized"))]
        let mirror = makeMirror()

        await mirror.setEnabled(true)

        XCTAssertFalse(mirror.isEnabled)
        XCTAssertEqual(mirror.lastError, "GitHub 登录已失效：在终端重新运行 gh auth login")
    }

    /// 库目录已经是别的仓库：那是用户自己的，不替他换 origin——本地这一步排在建远程仓库之前
    func testAForeignRepositoryInTheLibraryFolderIsLeftAlone() async throws {
        let foreign = FakeGitRepo(initialized: true, remote: "https://github.com/someone/else.git")
        try replayFreshRepository()
        let mirror = makeMirror(repo: foreign)

        await mirror.setEnabled(true)

        XCTAssertFalse(mirror.isEnabled)
        XCTAssertEqual(
            mirror.lastError,
            GitHubMirrorError.foreignRepository(remote: "https://github.com/someone/else.git").localizedDescription
        )
        XCTAssertEqual(transport.requests.map(\.path), ["user", "repos/GaoZimeng0425/curator-library"], "本地被拒在前：不在 GitHub 上留下没人用的仓库")
        let calls = await foreign.calls
        XCTAssertFalse(calls.contains { $0.hasPrefix("initialize") || $0.hasPrefix("setRemote") })
    }

    /// 接好之后的每一轮只跑 git：不再问接口、不再要令牌
    func testLaterRoundsDoNotAskTheAPIAgain() async throws {
        try replayFreshRepository()
        let mirror = makeMirror()
        await mirror.setEnabled(true)
        let asked = transport.requests.count

        await mirror.syncNow()

        let pushes = await repo.count(of: "push")
        XCTAssertEqual(transport.requests.count, asked)
        XCTAssertEqual(pushes, 2)
    }

    /// 下次启动：开关与身份是存下来的，不用再走接口，直接把没推完的补推一轮
    func testStartingPushesWhatWasLeftOverWithoutAskingTheAPIAgain() async throws {
        try replayFreshRepository()
        await makeMirror().setEnabled(true)
        let relaunchRepo = FakeGitRepo(initialized: true, remote: Self.origin)
        let mirror = makeMirror(repo: relaunchRepo)

        XCTAssertTrue(mirror.isEnabled)
        XCTAssertEqual(mirror.repositoryLabel, "GaoZimeng0425/curator-library")
        XCTAssertEqual(mirror.lastSyncedAt, clock.now)
        mirror.start(delay: .milliseconds(10))

        await waitUntil { await relaunchRepo.count(of: "push") == 1 && mirror.phase == .idle }
        let pushes = await relaunchRepo.count(of: "push")
        XCTAssertEqual(pushes, 1)
        XCTAssertEqual(transport.requests.count, 3, "接好了就只跑 git")
    }

    // MARK: 节奏

    /// 防抖窗口里的几笔改动合成一轮、一个提交
    func testWritesInsideTheDebounceWindowBecomeOneRound() async throws {
        try replayFreshRepository()
        let mirror = makeMirror(debounce: .milliseconds(300))
        await mirror.setEnabled(true)
        await repo.reset()

        for _ in 1 ... 5 {
            mirror.markDirty()
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(mirror.phase, .pending)

        await waitUntil { await self.repo.count(of: "push") == 1 && mirror.phase == .idle }
        let pushes = await repo.count(of: "push")
        let commits = await repo.count(of: "commit")
        XCTAssertEqual(pushes, 1)
        XCTAssertEqual(commits, 1, "五笔改动 = 一个提交")
    }

    func testNothingHappensWhileTheSwitchIsOff() async throws {
        let mirror = makeMirror()

        mirror.markDirty()
        mirror.markDirty()
        await mirror.syncNow()
        try await Task.sleep(for: .milliseconds(150))

        let calls = await repo.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertFalse(mirror.isSwitchedOn)
    }

    func testTurningItOffCancelsThePendingRound() async throws {
        try replayFreshRepository()
        let mirror = makeMirror(debounce: .milliseconds(300))
        await mirror.setEnabled(true)
        await repo.reset()
        mirror.markDirty()
        XCTAssertEqual(mirror.phase, .pending)

        await mirror.setEnabled(false)

        XCTAssertFalse(mirror.isEnabled)
        XCTAssertFalse(mirror.isSwitchedOn)
        XCTAssertEqual(mirror.phase, .idle)
        try await Task.sleep(for: .milliseconds(400))
        let pushes = await repo.count(of: "push")
        XCTAssertEqual(pushes, 0, "关掉之后不再推")
        XCTAssertFalse(defaults.bool(forKey: GitHubMirror.enabledKey))
    }

    /// 推的这一轮里又写了东西：不算丢，推完再排一轮
    func testWritesDuringARoundAreFollowedByAnotherRound() async throws {
        try replayFreshRepository()
        let mirror = makeMirror(debounce: .milliseconds(20))
        await mirror.setEnabled(true)
        await repo.reset()
        await repo.setDuringNextPush { mirror.markDirty() }

        mirror.markDirty()
        await waitUntil { await self.repo.count(of: "push") == 2 && mirror.phase == .idle }
        try await Task.sleep(for: .milliseconds(150))

        let pushes = await repo.count(of: "push")
        XCTAssertEqual(pushes, 2, "第二轮推的是第一轮期间写下的；之后再没有新的就停")
    }

    // MARK: 推不成

    func testAFailedPushKeepsTheSwitchOnAndIsRetried() async throws {
        try replayFreshRepository()
        let mirror = makeMirror()
        await repo.fail(step: "push", error: GitCommandError(command: "push", status: 128, output: "stub: 网络不通"))

        await mirror.setEnabled(true)

        XCTAssertTrue(mirror.isEnabled, "推不成不等于要关掉开关")
        XCTAssertEqual(mirror.phase, .failed)
        XCTAssertEqual(mirror.lastError, "git push 没做成：stub: 网络不通")
        XCTAssertTrue(mirror.canSyncNow)
        XCTAssertNil(mirror.lastSyncedAt, "没推成功就不记时间")
        XCTAssertTrue(defaults.bool(forKey: GitHubMirror.enabledKey))

        await waitUntil { await self.repo.count(of: "push") == 2 && mirror.phase == .idle }
        XCTAssertNil(mirror.lastError)
        XCTAssertEqual(mirror.lastSyncedAt, clock.now)
    }

    /// origin 上有本地没有的提交：不自动重试，更不强推，原因里带该怎么合回来
    func testARespectedRejectionIsNeitherRetriedNorForced() async throws {
        try replayFreshRepository()
        let mirror = makeMirror()
        await repo.failAlways(step: "push", error: GitPushRejectedError(output: "stub: 被拒"))

        await mirror.setEnabled(true)
        await mirror.syncNow()
        try await Task.sleep(for: .milliseconds(200))

        let pushes = await repo.count(of: "push")
        XCTAssertEqual(pushes, 2, "只有第一次和手点的这一次：被拒不自动重试")
        XCTAssertEqual(mirror.phase, .failed)
        XCTAssertEqual(
            mirror.lastError?.contains("不覆盖"), true, mirror.lastError ?? "没有原因"
        )
        XCTAssertEqual(
            mirror.lastError?.contains("git -C \"\(root.path)\" pull --rebase"), true, mirror.lastError ?? "没有原因"
        )
    }

    func testRetriesGiveUpAfterTheScheduledIntervalsUntilSomeoneAsksAgain() async throws {
        try replayFreshRepository()
        let mirror = makeMirror(retry: [.milliseconds(20), .milliseconds(20), .milliseconds(20)])
        await repo.failAlways(step: "push", error: GitCommandError(command: "push", status: 128, output: "stub: 网络不通"))

        await mirror.setEnabled(true)

        await waitUntil { await self.repo.count(of: "push") == 4 && mirror.phase == .failed }
        try await Task.sleep(for: .milliseconds(200))
        let gaveUp = await repo.count(of: "push")
        XCTAssertEqual(gaveUp, 4, "第一次 + 三次重试，然后停手")

        await repo.heal("push")
        await mirror.syncNow()
        let asked = await repo.count(of: "push")
        XCTAssertEqual(asked, 5, "「立即同步」随时可以再试")
        XCTAssertEqual(mirror.phase, .idle)
    }

    // MARK: 快照副本与库里的写入

    func testSnapshotsAreCopiedIntoTheLibraryRootBeforeStaging() async throws {
        let snapshots = scratch.appending(path: "sources", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: snapshots, withIntermediateDirectories: true)
        let snapshot = Data(#"{"version":1}"#.utf8)
        try snapshot.write(to: snapshots.appending(path: "bilibili.json"))
        try replayFreshRepository()
        let mirror = makeMirror(snapshots: snapshots)
        let seen = SeenBox()
        let copy = root.appending(path: "_sources/bilibili.json")
        await repo.setOnStageAll { seen.copyExistedWhenStaging = FileManager.default.fileExists(atPath: copy.path) }

        await mirror.setEnabled(true)

        XCTAssertEqual(try Data(contentsOf: copy), snapshot, "副本与正本一字不差")
        XCTAssertEqual(seen.copyExistedWhenStaging, true, "暂存的时候副本已经在库根里")
    }

    /// 资料库的六个写方法，写成一次响一次——GitHub 同步靠它知道「有改动要推」
    func testEveryLibraryWriteAnnouncesItselfOnce() throws {
        let library = WikiLibrary(root: root)
        var announcements = 0
        library.onDiskChange = { announcements += 1 }
        let saved = try library.create(WikiItem(
            id: WikiID.derive(from: "example.com/c1"),
            title: "一条",
            url: "https://example.com/c1",
            type: .article
        ))
        XCTAssertEqual(announcements, 1, "create")

        _ = try library.patch(id: saved.id, note: "改一条")
        XCTAssertEqual(announcements, 2, "update（patch 走它）")

        _ = try library.move(id: saved.id, toDirectory: "AI")
        XCTAssertEqual(announcements, 3, "move")

        let page = try library.writePage(slug: nil, title: "一页", summary: "", body: "正文")
        XCTAssertEqual(announcements, 4, "writePage")

        try library.deletePage(slug: page.page.slug)
        XCTAssertEqual(announcements, 5, "deletePage")

        try library.delete(id: saved.id)
        XCTAssertEqual(announcements, 6, "delete")

        library.onDiskChange = nil
        XCTAssertNoThrow(try library.create(WikiItem(id: WikiID.derive(from: "example.com/c2"), title: "两条", url: "https://example.com/c2", type: .article)))
        XCTAssertEqual(announcements, 6, "没人听的时候什么都不发生")
    }

    /// 来源目录存下新快照时响一声（Dia 一路全是回放，不出网）
    func testSavingASourceSnapshotAnnouncesItself() async {
        let library = WikiLibrary(root: root)
        let browser = SourceBrowser(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: MetadataFetcher(), defaultSource: .sync),
            store: SourceSnapshotStore(directory: scratch.appending(path: "sources", directoryHint: .isDirectory)),
            bilibiliTransport: OfflineBilibiliTransport(),
            // 会话用临时目录里的凭证文件：测试绝不碰真实登录态
            bilibiliSession: BilibiliSession(store: BilibiliCredentialStore(baseURL: scratch)),
            github: GitHubStarsClient(transport: OfflineGitHubTransport(), tokenProvider: { "stub-token" }),
            readDiaTabs: { [] },
            loadBookmarks: { DiaBookmarkLibrary(roots: [], unreadable: []) }
        )
        var announcements = 0
        browser.onSnapshotSaved = { announcements += 1 }

        await browser.sync(section: .dia)

        XCTAssertEqual(announcements, 1)
        XCTAssertTrue(browser.hasSnapshot(.dia))
    }

    // MARK: 原因怎么说

    func testMessagesSayWhatHappenedAndWhatToDo() {
        let root = URL(fileURLWithPath: "/Users/me/Curator")

        let rejected = GitHubMirror.message(for: GitPushRejectedError(output: "! [rejected]"), root: root)
        XCTAssertEqual(rejected.contains("Curator 不覆盖它们"), true, rejected)
        XCTAssertEqual(rejected.contains("git -C \"/Users/me/Curator\" pull --rebase"), true, rejected)

        XCTAssertEqual(
            GitHubMirror.message(for: GitCommandError(command: "push", status: 128, output: "warning: 什么什么\n\nfatal: 连不上\n"), root: root),
            "git push 没做成：fatal: 连不上",
            "取最后一行有内容的"
        )
        XCTAssertEqual(
            GitHubMirror.message(for: GitCommandError(command: "fetch", status: 128, output: "\n"), root: root),
            "git fetch 没做成：没有输出"
        )
        XCTAssertEqual(
            GitHubMirror.message(for: GitMissingError(), root: root).contains("xcode-select --install"), true
        )
        XCTAssertEqual(GitHubMirror.message(for: GitHubStarsError.notLoggedIn("先登录"), root: root), "先登录")
    }

    func testOnlyFailuresThatMayHealThemselvesAreRetried() {
        XCTAssertFalse(GitHubMirror.isWorthRetrying(GitHubStarsError.notLoggedIn("x")))
        XCTAssertFalse(GitHubMirror.isWorthRetrying(GitHubStarsError.malformed))
        XCTAssertFalse(GitHubMirror.isWorthRetrying(GitPushRejectedError(output: "")))
        XCTAssertFalse(GitHubMirror.isWorthRetrying(GitMissingError()))
        XCTAssertFalse(GitHubMirror.isWorthRetrying(GitHubMirrorError.repositoryNotPrivate("a/b")))
        XCTAssertTrue(GitHubMirror.isWorthRetrying(GitCommandError(command: "push", status: 128, output: "")))
        XCTAssertTrue(GitHubMirror.isWorthRetrying(GitHubStarsError.network("连不上")))
    }

    // MARK: 内部

    private func makeMirror(
        repo: FakeGitRepo? = nil,
        snapshots: URL? = nil,
        token: String? = "stub-token",
        debounce: Duration = .milliseconds(40),
        retry: [Duration] = [.milliseconds(40), .milliseconds(40), .milliseconds(40)]
    ) -> GitHubMirror {
        let fake: FakeGitRepo = repo ?? self.repo
        let defaults: UserDefaults = defaults
        let clock = clock
        return GitHubMirror(
            library: WikiLibrary(root: root),
            transport: transport,
            tokenProvider: {
                guard let token else {
                    throw GitHubStarsError.notLoggedIn("还没有登录 GitHub：在终端运行 gh auth login 后再同步")
                }
                return token
            },
            makeRepo: { _, _ in fake },
            snapshotDirectory: snapshots,
            defaults: defaults,
            debounce: debounce,
            retryIntervals: retry,
            now: { clock.now }
        )
    }

    /// 接仓库要问的接口，按次序回放：账号 → 名下没有同名的 → 建一个私有的
    private func replayFreshRepository() throws {
        transport.replies = try [
            (200, GitHubSyncFixtures.data("user")),
            (404, GitHubSyncFixtures.data("repo-not-found")),
            (201, GitHubSyncFixtures.data("repo-private")),
        ]
    }

    /// 名下已有同名的私有仓库
    private func replayExistingRepository() throws {
        transport.replies = try [
            (200, GitHubSyncFixtures.data("user")),
            (200, GitHubSyncFixtures.data("repo-private")),
        ]
    }

    /// 轮询到条件成立或超时（编排是异步的：防抖与重试都靠 Task.sleep）
    private func waitUntil(timeout: Duration = .seconds(5), until condition: () async -> Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while await !condition(), clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

extension FakeGitRepo {
    func fail(step: String, error: any Error) {
        failOnce = (step, error)
    }

    func failAlways(step: String, error: any Error) {
        failAlways = (step, error)
    }

    func heal(_ step: String) {
        failAlways = nil
    }

    func setDuringNextPush(_ hook: @escaping @MainActor @Sendable () -> Void) {
        duringNextPush = hook
    }

    func setOnStageAll(_ hook: @escaping @MainActor @Sendable () -> Void) {
        onStageAll = hook
    }
}
