import Foundation
import Observation
import os

// MARK: - GitHub 同步（资料库 → GitHub 私有仓库的镜像：开关、防抖、重试、状态都在这里）

//
// 2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」「可以, 来源快照我也想保存」。
// 口径（他点头的）：私有仓库；单向——Mac 是唯一的事实来源，GitHub 上是只读镜像、不拉回
// （「资料库只经应用修改」）；推整个库（目录、条目、`_wiki/`）加来源快照的副本；入口在设置「资料库」里。
// 节奏：库里写了东西就记一笔，最后一次改动约 30 秒后推一轮（一批收录 = 一个提交）；推不成按 1 / 5 / 15 分钟
// 重试，之后等下一次改动、「立即同步」或下次启动。绝不强推：远程上有本地没有的提交时只报告。
// 登录沿用本机 gh（令牌不落盘）：接仓库时问 gh 要令牌调接口（查账号、查 / 建私有仓库），
// 之后每轮只有 git，推送由 git 经 gh 的凭据助手完成。
// 编排不出网也不跑 git：仓库与接口都是注入的，单测用假仓库与桩（GitHubMirrorTests）。

/// 同步替用户踩住的三种「不做」：都不该悄悄替他决定
nonisolated enum GitHubMirrorError: Error, Equatable {
    /// 库目录已经是个 git 仓库，origin 却不是 Curator 建的那个：那是用户自己的仓库，不动
    case foreignRepository(remote: String)
    /// GitHub 上已有同名的公开仓库：不把资料库推到公开的地方
    case repositoryNotPrivate(String)
    /// 接口的返回不是预期的 JSON 形状
    case malformedResponse
}

extension GitHubMirrorError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case let .foreignRepository(remote):
            "资料库目录已经是一个 git 仓库，远程是 \(remote)，不是 Curator 建的那个。Curator 不改别的仓库：换一个资料库目录，或先把这个目录里的 .git 移走再打开。"
        case let .repositoryNotPrivate(name):
            "GitHub 上已经有同名的公开仓库 \(name)。为了不把资料库公开，Curator 没有推送：把它改成私有后再试。"
        case .malformedResponse:
            "GitHub 接口的返回不是预期的形状。"
        }
    }
}

@Observable
@MainActor
final class GitHubMirror {
    nonisolated enum Phase: Equatable, Sendable {
        /// 没有要推的东西
        case idle
        /// 刚打开开关：验证登录、建仓库、接历史
        case connecting
        /// 有改动在等防抖
        case pending
        case syncing
        case failed
    }

    /// GitHub 上登录的账号；提交署名由它推出来
    nonisolated struct Identity: Equatable, Sendable {
        let login: String
        let id: Int

        var author: LibraryGitRepo.Author {
            LibraryGitRepo.Author(login: login, id: id)
        }
    }

    nonisolated static let repositoryName = "curator-library"
    nonisolated static let repositoryDescription = "Curator 资料库镜像（由 Curator 自动推送）"
    nonisolated static let defaultBranchName = "main"
    nonisolated static let remoteBase = "https://github.com"
    nonisolated static let debounceInterval: Duration = .seconds(30)
    /// 推送没做成时的重试间隔；三次都还不行就等下一次改动、「立即同步」或下次启动
    nonisolated static let retryIntervals: [Duration] = [.seconds(60), .seconds(300), .seconds(900)]

    nonisolated static let enabledKey = "githubSync.enabled"
    nonisolated static let lastSyncedKey = "githubSync.lastSyncedAt"
    nonisolated static let loginKey = "githubSync.login"
    nonisolated static let userIDKey = "githubSync.userID"
    nonisolated static let branchKey = "githubSync.branch"

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Curator", category: "github-sync")
    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private let library: WikiLibrary
    private let rest: GitHubRepoClient
    private let tokenProvider: () async throws -> String
    private let makeRepo: (URL, LibraryGitRepo.Author?) -> any LibraryGitReposing
    private let snapshotDirectory: URL?
    private let defaults: UserDefaults
    private let debounce: Duration
    private let retryIntervals: [Duration]
    private let now: () -> Date

    /// 开关（存盘）。打开的过程中还没接好时是 false——界面上亮着的是 isSwitchedOn
    private(set) var isEnabled: Bool
    private(set) var phase: Phase
    /// 最近一次没做成的原因；做成了清空。开关弹回关之后也留着，让人看到为什么
    private(set) var lastError: String?
    private(set) var lastSyncedAt: Date?
    private(set) var identity: Identity?
    /// 远程仓库的默认分支（沿用已有仓库的；新建的是 main）
    private(set) var branch: String?
    private(set) var isSyncing = false

    /// 等待中的那一轮（防抖或重试）；同一时刻只留一个
    @ObservationIgnored private var pendingTask: Task<Void, Never>?
    @ObservationIgnored private var scheduleTicket: UInt64 = 0
    /// 打开开关途中被关掉 = 作废这一轮
    @ObservationIgnored private var enableTicket: UInt64 = 0
    @ObservationIgnored private var writeCount: UInt64 = 0
    @ObservationIgnored private var retryAttempt = 0
    /// 已经接好的库目录（仓库在、origin 是 Curator 建的那个）；换了库目录要重新接
    @ObservationIgnored private var readyRoot: URL?

    init(
        library: WikiLibrary,
        transport: any GitHubRESTTransport,
        tokenProvider: @escaping () async throws -> String,
        makeRepo: @escaping (URL, LibraryGitRepo.Author?) -> any LibraryGitReposing,
        snapshotDirectory: URL?,
        defaults: UserDefaults,
        debounce: Duration = GitHubMirror.debounceInterval,
        retryIntervals: [Duration] = GitHubMirror.retryIntervals,
        now: @escaping () -> Date = { .now }
    ) {
        self.library = library
        rest = GitHubRepoClient(transport: transport)
        self.tokenProvider = tokenProvider
        self.makeRepo = makeRepo
        self.snapshotDirectory = snapshotDirectory
        self.defaults = defaults
        self.debounce = debounce
        self.retryIntervals = retryIntervals
        self.now = now

        isEnabled = defaults.bool(forKey: Self.enabledKey)
        lastSyncedAt = defaults.object(forKey: Self.lastSyncedKey) as? Date
        if let login = defaults.string(forKey: Self.loginKey), defaults.object(forKey: Self.userIDKey) != nil {
            identity = Identity(login: login, id: defaults.integer(forKey: Self.userIDKey))
        } else {
            identity = nil
        }
        branch = defaults.string(forKey: Self.branchKey)
        phase = .idle
    }

    /// 应用用的那一套：接口与令牌都来自本机 gh，快照目录是 App Support 里那一份，真跑 git
    convenience init(library: WikiLibrary) {
        self.init(
            library: library,
            transport: GitHubSession(),
            tokenProvider: GitHubCLI.authToken,
            makeRepo: { root, author in LibraryGitRepo(root: root, author: author) },
            snapshotDirectory: SourceSnapshotStore.defaultDirectory(),
            defaults: .standard
        )
    }

    // MARK: 界面读的

    /// 开关的值：打开的过程中（验证登录、建仓库）就先亮着，免得点了像没反应
    var isSwitchedOn: Bool {
        isEnabled || phase == .connecting
    }

    var canSyncNow: Bool {
        isEnabled && !isSyncing && phase != .connecting
    }

    var repositoryLabel: String? {
        identity.map { "\($0.login)/\(Self.repositoryName)" }
    }

    var repositoryURL: URL? {
        identity.flatMap { URL(string: "\(Self.remoteBase)/\($0.login)/\(Self.repositoryName)") }
    }

    // MARK: 动作

    /// 设置里的开关。打开 = 接好仓库、立刻推第一次；没接成开关不落、原因留在 lastError
    func setEnabled(_ on: Bool) async {
        if !on {
            enableTicket &+= 1
            isEnabled = false
            defaults.set(false, forKey: Self.enabledKey)
            pendingTask?.cancel()
            pendingTask = nil
            if !isSyncing {
                phase = .idle
            }
            return
        }
        guard !isEnabled, phase != .connecting else { return }
        enableTicket &+= 1
        let ticket = enableTicket
        phase = .connecting
        lastError = nil
        do {
            try await prepare()
            // 途中被关掉了：仓库已经接好，但开关不落
            guard enableTicket == ticket else {
                phase = .idle
                return
            }
            isEnabled = true
            defaults.set(true, forKey: Self.enabledKey)
            phase = .idle
        } catch {
            guard enableTicket == ticket else {
                phase = .idle
                return
            }
            lastError = Self.message(for: error, root: library.root)
            Self.log.error("GitHub 同步没有接上：\(String(describing: error), privacy: .public)")
            phase = .failed
            return
        }
        await runSync()
    }

    /// 库里写了东西、或来源存了新的快照：记一笔，等改动停下再推。
    /// 正在推的时候记的笔不算丢——推完发现数字变了会自己再排一轮
    func markDirty() {
        guard isEnabled else { return }
        writeCount &+= 1
        guard phase != .connecting, phase != .syncing else { return }
        scheduleSync(after: debounce, showsPending: true)
    }

    /// 「立即同步」：不等防抖
    func syncNow() async {
        guard canSyncNow else { return }
        await runSync()
    }

    /// 随应用启动（开关开着时组合根才调）：隔几秒推一轮——上次退出时有没推完的，或库目录换过了
    func start(delay: Duration = .seconds(8)) {
        guard isEnabled else { return }
        scheduleSync(after: delay, showsPending: false)
    }

    // MARK: 一轮同步

    private func runSync() async {
        guard isEnabled, !isSyncing else { return }
        isSyncing = true
        let writesAtStart = writeCount
        pendingTask?.cancel()
        pendingTask = nil
        phase = .syncing
        var failure: (any Error)?
        do {
            try await mirror()
            lastError = nil
            lastSyncedAt = now()
            defaults.set(lastSyncedAt, forKey: Self.lastSyncedKey)
            retryAttempt = 0
        } catch {
            lastError = Self.message(for: error, root: library.root)
            Self.log.error("GitHub 同步没做成：\(String(describing: error), privacy: .public)")
            phase = .failed
            failure = error
        }
        isSyncing = false
        if writeCount != writesAtStart {
            // 推的这一轮里又写了东西：再排一轮
            scheduleSync(after: debounce, showsPending: true)
        } else if let failure {
            scheduleRetry(after: failure)
        } else {
            phase = .idle
        }
    }

    /// 推不成的多半是网络（断网、刚睡醒）：隔一会儿再试。
    /// 再试也没用的不重试——没登录、同名的公开仓库、推送被拒、没装 git
    private func scheduleRetry(after error: Error) {
        guard retryAttempt < retryIntervals.count, Self.isWorthRetrying(error) else { return }
        let delay = retryIntervals[retryAttempt]
        retryAttempt += 1
        scheduleSync(after: delay, showsPending: false)
    }

    /// delay 之后推一轮；再排就把上一个等待中的作废（计时重置）
    private func scheduleSync(after delay: Duration, showsPending: Bool) {
        guard isEnabled, !isSyncing else { return }
        pendingTask?.cancel()
        if showsPending {
            phase = .pending
        }
        scheduleTicket &+= 1
        let ticket = scheduleTicket
        pendingTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled, scheduleTicket == ticket else { return }
            pendingTask = nil
            await runSync()
        }
    }

    /// 一轮的活：接好仓库（没接过的话）→ 快照副本落进库根 → 暂存、提交、推送
    private func mirror() async throws {
        if readyRoot != library.root.standardizedFileURL {
            try await prepare()
        }
        let repo = makeRepo(library.root, identity?.author)
        try await exportSnapshots()
        try await repo.stageAll()
        _ = try await repo.commit(message: "Curator 同步 \(Self.timestamp(now()))")
        // 空资料库一个提交都没有：没有东西可推，不算失败
        if try await repo.hasCommits() {
            try await repo.push(branch: branch ?? Self.defaultBranchName)
        }
    }

    /// 把库目录接成一个推得到 GitHub 的仓库：登录的是谁、名下有没有同名仓库（没有就建私有的）、
    /// 本地 init、origin 指过去、远程已有历史就接上。已经接好的话一步都不走
    private func prepare() async throws {
        let root = library.root
        // 已经接好的样子：库目录是仓库、origin 就是 Curator 建的那个——之后每一轮都只跑 git
        if let identity, await isPrepared(root: root, login: identity.login) {
            readyRoot = root.standardizedFileURL
            return
        }
        let repo = makeRepo(root, identity?.author)

        let token = try await tokenProvider()
        let user = try await rest.user(token: token)
        let expected = Self.remoteURL(login: user.login)
        let existing = try await rest.repository(owner: user.login, name: Self.repositoryName, token: token)
        if let existing, !existing.isPrivate {
            throw GitHubMirrorError.repositoryNotPrivate(existing.fullName)
        }
        // 库目录已经是个仓库、origin 却是别的地址：那是用户自己的仓库，不动——
        // 这一步排在建远程仓库之前，省得本地被拒了却在 GitHub 上留下一个用不到的仓库
        if let remote = try await repo.remoteURL(), remote != expected {
            throw GitHubMirrorError.foreignRepository(remote: remote)
        }
        let branch: String = if let existing {
            existing.defaultBranch
        } else {
            try await rest.createPrivateRepository(named: Self.repositoryName, token: token).defaultBranch
        }
        if try await !repo.isInitialized() {
            try await repo.initialize(branch: branch)
        }
        try Self.ensureIgnoreFile(in: root)
        if try await repo.remoteURL() != expected {
            try await repo.setRemote(url: expected)
        }
        // 远程仓库早就有历史（换过库目录、删过 .git、重装过）：接上它，第一个提交就落在远程最新那一个后面
        if existing != nil, try await !repo.hasCommits() {
            try await repo.adoptRemoteHistory(branch: branch)
        }

        identity = Identity(login: user.login, id: user.id)
        self.branch = branch
        defaults.set(user.login, forKey: Self.loginKey)
        defaults.set(user.id, forKey: Self.userIDKey)
        defaults.set(branch, forKey: Self.branchKey)
        readyRoot = root.standardizedFileURL
    }

    /// 库目录是仓库、origin 就是这个账号名下 Curator 建的那个；哪一步读不出来都按「没接好」算
    private func isPrepared(root: URL, login: String) async -> Bool {
        let repo = makeRepo(root, identity?.author)
        do {
            guard try await repo.isInitialized() else { return false }
            return try await repo.remoteURL() == Self.remoteURL(login: login)
        } catch {
            return false
        }
    }

    /// 来源快照的副本落进库根的 _sources/（内容没变就不动文件）
    private func exportSnapshots() async throws {
        let source = snapshotDirectory
        let root = library.root
        try await Task.detached(priority: .utility) {
            _ = try SourceSnapshotMirror.sync(from: source, to: root)
        }.value
    }

    // MARK: 纯函数

    nonisolated static func remoteURL(login: String) -> String {
        "\(remoteBase)/\(login)/\(repositoryName).git"
    }

    /// .gitignore 只在没有的时候写：用户自己改过的不覆盖
    nonisolated static func ensureIgnoreFile(in root: URL) throws {
        let url = root.appending(path: LibraryGitRepo.ignoreFileName)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try Data(LibraryGitRepo.ignoreContents.utf8).write(to: url, options: .atomic)
    }

    /// 「2026-12-07 14:03」：提交说明与设置里的「上次同步」同一个写法
    static func timestamp(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    nonisolated static func isWorthRetrying(_ error: Error) -> Bool {
        switch error {
        case GitHubStarsError.notLoggedIn, GitHubStarsError.malformed: false
        case is GitHubMirrorError, is GitPushRejectedError, is GitMissingError: false
        default: true
        }
    }

    /// 没做成的原因翻成能看懂的一句话（设置里原样显示）
    nonisolated static func message(for error: Error, root: URL) -> String {
        switch error {
        case let error as GitHubStarsError:
            switch error {
            case let .notLoggedIn(text), let .rateLimited(text), let .api(text), let .network(text):
                text
            case .malformed:
                GitHubMirrorError.malformedResponse.localizedDescription
            }
        case let error as GitHubMirrorError:
            error.localizedDescription
        case let error as GitCommandError:
            "git \(error.command) 没做成：\(error.lastLine)"
        case is GitPushRejectedError:
            "GitHub 仓库上有本地没有的提交（可能在网页上改过，或另一台电脑推过），Curator 不覆盖它们。"
                + " 在终端运行 git -C \"\(root.path)\" pull --rebase 把远端的改动合回来，再点「立即同步」。"
        case is GitMissingError:
            "没有找到 git 命令行工具。在终端运行 xcode-select --install 装好后再试"
        default:
            error.localizedDescription
        }
    }
}
