import Foundation
import Observation

// MARK: - GitHub 同步中心（规范 §4.5）：设置 + 界面状态 + 调度

//
// 同步本身在 LibrarySyncEngine（actor）里串行跑；这里只在主线程上管三件事：
// 什么时候跑（启动 / 定时 / 写入后倒计时 / 手动 / 退出前）、把结局翻成界面状态、
// 拉到远端改动后让资料库重新读盘。外部世界（git / gh）全经 SyncToolchain；
// 单测换成假的，时钟与 sleep 也可拨。

@Observable
@MainActor
final class GitHubSyncCenter {
    private(set) var settings: SyncSettings
    private(set) var environment: SyncEnvironment = .unknown
    private(set) var linkState: SyncLinkState = .unknown
    private(set) var phase: SyncPhase = .idle
    private(set) var lastSyncDate: Date?
    private(set) var lastError: String?
    /// 资料库里还没提交的改动数（看目录状态时刷新、写入后累加；同步成功清零）
    private(set) var pendingChanges = 0
    /// 冲突之后自动同步停住，直到一次手动同步成功
    private(set) var conflictPaused = false
    private(set) var isBusy = false

    /// 拉到远端改动后调用——App 用它让资料库重新读盘
    var onRemoteChanges: (@MainActor () -> Void)?

    nonisolated static let writeSettleDelay: TimeInterval = 10
    nonisolated static let cooldown: TimeInterval = 10
    nonisolated static let launchWaitLimit: TimeInterval = 30
    nonisolated static let quitWaitLimit: TimeInterval = 10
    nonisolated static let backoffCap: TimeInterval = 3600
    private static let launchPollInterval: TimeInterval = 0.25

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private let defaults: UserDefaults
    private let rootProvider: @MainActor () -> URL
    private let toolchain: any SyncToolchain
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let now: @Sendable () -> Date
    private var environmentTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?
    private var rerunRequested = false
    private var lastSyncFinishedAt: Date?
    private var consecutiveFailures = 0

    init(
        defaults: UserDefaults = .standard,
        rootProvider: @escaping @MainActor () -> URL,
        toolchain: any SyncToolchain,
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        settings = SyncSettings.load(from: defaults)
        self.defaults = defaults
        self.rootProvider = rootProvider
        self.toolchain = toolchain
        self.sleep = sleep
        self.now = now
    }

    // MARK: 给界面看的

    var statusLine: String {
        let time = lastSyncDate.map { Self.timeFormatter.string(from: $0) } ?? ""
        return GitHubSyncStatus.line(
            phase: phase,
            lastSyncDate: lastSyncDate,
            lastError: lastError,
            pendingChanges: pendingChanges,
            timeText: time
        )
    }

    var repositoryWebURL: URL? {
        GitHubRepoName.webURL(for: settings.repository)
    }

    /// 资料库目录是空的（新机器）——这时只给「从仓库克隆」
    var isLibraryEmpty: Bool {
        if case let .unlinked(empty, _) = linkState {
            return empty
        }
        return false
    }

    /// 输入框预填：目录已经是某个仓库的克隆 → 它的远端；以前关联过 → 那个仓库；
    /// 都没有 →「登录名/curator-library」（规范 §4.5 的默认值）
    var suggestedRepository: String {
        if case let .unlinked(_, suggested) = linkState, let suggested {
            return suggested
        }
        if !settings.repository.isEmpty {
            return settings.repository
        }
        if case let .ready(login) = environment {
            return "\(login)/curator-library"
        }
        return ""
    }

    func currentTimerInterval() -> TimeInterval {
        Self.timerInterval(baseMinutes: settings.pullIntervalMinutes, consecutiveFailures: consecutiveFailures)
    }

    // MARK: 启动与探测

    /// App 启动时调一次：探测环境、看关联状态、起定时器。测试宿主与 --curator-* 启动不调
    func start() {
        Task { await self.checkEnvironment() }
        startTimer()
    }

    /// 探测 git / gh / 登录，再看资料库目录的关联状态；同时来几次只探测一回
    func checkEnvironment() async {
        if let environmentTask {
            await environmentTask.value
            return
        }
        let task = Task { await self.probeEnvironment() }
        environmentTask = task
        await task.value
        environmentTask = nil
    }

    private func probeEnvironment() async {
        environment = await toolchain.detectEnvironment()
        await refreshStatus()
    }

    /// 重新看一眼资料库目录的仓库状态（改了资料库目录、关联、同步之后都调）
    func refreshStatus() async {
        guard isReady else {
            linkState = .unknown
            return
        }
        linkState = .checking
        let root = rootProvider()
        do {
            let state = try await toolchain.inspect(root: root)
            pendingChanges = state.dirtyPathCount
            linkState = Self.linkState(for: state, settings: settings, libraryIsEmpty: Self.libraryIsEmpty(at: root))
        } catch {
            linkState = .broken(reason: "读不出资料库目录的仓库状态")
        }
    }

    /// 资料库目录换了（设置 › 资料库）：关联状态按新目录重看；上一个目录留下的失败、冲突状态不带过来
    func rootDidChange() {
        lastError = nil
        pendingChanges = 0
        conflictPaused = false
        if case .conflict = phase {
            phase = .idle
        }
        // 当下就不再按旧目录的「已关联」起自动同步
        if isReady {
            linkState = .checking
        }
        Task { await self.refreshStatus() }
    }

    /// 目录的仓库状态 → 关联情形
    nonisolated static func linkState(
        for state: GitRepositoryState,
        settings: SyncSettings,
        libraryIsEmpty: Bool
    ) -> SyncLinkState {
        let remote = state.remoteURL.flatMap { GitHubRepoName.fromRemoteURL($0) }
        guard state.isRepository, let remote else {
            return .unlinked(libraryIsEmpty: libraryIsEmpty, suggestedRepository: nil)
        }
        guard settings.isLinked else {
            return .unlinked(libraryIsEmpty: libraryIsEmpty, suggestedRepository: remote)
        }
        guard remote == settings.repository else {
            return .broken(reason: "这个目录关联的是另一个仓库 \(remote)")
        }
        // 变基做到一半时 HEAD 游离，但目录仍然关联着：下一轮同步开头会先把它退回
        if state.isRebaseInProgress {
            return .linked
        }
        guard state.currentBranch == settings.branch else {
            return .broken(reason: "当前分支是 \(state.currentBranch ?? "空")，不是 \(settings.branch)")
        }
        return .linked
    }

    /// 资料库目录里除了隐藏文件与空目录之外什么都没有 = 空（新机器的初始态）
    nonisolated static func libraryIsEmpty(at root: URL) -> Bool {
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard
            let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )
        else { return true }
        for case let url as URL in enumerator {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if !isDirectory {
                return false
            }
        }
        return true
    }

    // MARK: 触发

    /// App 每次写完资料库调一次：重置 10 秒倒计时，到点跑一轮
    func noteLocalWrite() {
        guard settings.enabled else { return }
        pendingChanges += 1
        scheduleWriteSettled(delay: Self.writeSettleDelay)
    }

    /// 过一阵再跑一轮写入后的同步：期间又排了一次就重置倒计时
    private func scheduleWriteSettled(delay: TimeInterval) {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            guard let self else { return }
            try? await sleep(delay)
            guard !Task.isCancelled else { return }
            await performSync(trigger: .writeSettled)
        }
    }

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let interval = currentTimerInterval()
                try? await sleep(interval)
                guard !Task.isCancelled else { return }
                await timerFired()
            }
        }
    }

    /// 定时点到了（单测直接调）
    func timerFired() async {
        guard canAutoSync, !isBusy else { return }
        await performSync(trigger: .timer)
    }

    /// 下一次定时同步要等多久：基础间隔 × 2^连续失败次数，封顶 60 分钟
    nonisolated static func timerInterval(baseMinutes: Int, consecutiveFailures: Int) -> TimeInterval {
        let base = TimeInterval(max(1, baseMinutes) * 60)
        return min(base * pow(2, Double(max(0, consecutiveFailures))), backoffCap)
    }

    /// 启动时：第一次读盘之前先跑一轮，最多等 30 秒；没等到就让它自己跑完，不挡读盘
    func syncAtLaunch() async {
        guard settings.enabled, settings.isLinked else { return }
        let started = now()
        let finished = SyncFlag()
        Task {
            if case .unknown = self.environment {
                await self.checkEnvironment()
            }
            await self.performSync(trigger: .launch)
            finished.value = true
        }
        while !finished.value, now().timeIntervalSince(started) < Self.launchWaitLimit {
            try? await sleep(Self.launchPollInterval)
        }
    }

    /// 跑一轮同步并消化结局。nil = 这轮没跑（正忙，或条件不满足）
    @discardableResult
    func performSync(trigger: SyncTrigger) async -> SyncOutcome? {
        guard !isBusy else {
            rerunRequested = true
            return nil
        }
        let userInitiated = trigger == .manual || trigger == .quit
        guard settings.isLinked, userInitiated || canAutoSync else { return nil }
        if !userInitiated, let lastSyncFinishedAt, now().timeIntervalSince(lastSyncFinishedAt) < Self.cooldown {
            return nil
        }
        isBusy = true
        phase = .syncing(trigger)
        let outcome = await runEngine()
        isBusy = false
        lastSyncFinishedAt = now()
        apply(outcome)
        if rerunRequested {
            rerunRequested = false
            scheduleWriteSettled(delay: Self.cooldown)
        }
        return outcome
    }

    private func runEngine() async -> SyncOutcome {
        do {
            return try await toolchain.makeEngine(root: rootProvider()).sync(branch: settings.branch)
        } catch {
            return .failed(.tool(error.localizedDescription))
        }
    }

    private func apply(_ outcome: SyncOutcome) {
        switch outcome {
        case let .failed(failure):
            consecutiveFailures += 1
            lastError = failure.description
            phase = .idle
        case let .conflict(files):
            phase = .conflict(files)
            conflictPaused = true
            lastError = GitHubSyncStatus.line(
                phase: phase,
                lastSyncDate: nil,
                lastError: nil,
                pendingChanges: 0,
                timeText: ""
            )
        case .upToDate, .pushed:
            markSucceeded()
        case .pulled, .pulledAndPushed:
            markSucceeded()
            onRemoteChanges?()
        }
    }

    private func markSucceeded() {
        consecutiveFailures = 0
        conflictPaused = false
        lastError = nil
        lastSyncDate = now()
        pendingChanges = 0
        phase = .idle
    }

    /// 退出前：有没推的改动就尽量推掉，最多等 10 秒（在主线程上转运行循环，让同步跑完）
    func syncBeforeQuit() {
        guard settings.enabled, canAutoSync, pendingChanges > 0 || lastError != nil else { return }
        let finished = SyncFlag()
        Task {
            await self.performSync(trigger: .quit)
            finished.value = true
        }
        let deadline = Date().addingTimeInterval(Self.quitWaitLimit)
        while !finished.value, Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
    }

    // MARK: 设置

    func setEnabled(_ value: Bool) {
        settings.enabled = value
        persist()
    }

    func setPullInterval(minutes: Int) {
        guard SyncSettings.intervalChoices.contains(minutes) else { return }
        settings.pullIntervalMinutes = minutes
        persist()
        startTimer()
    }

    private func persist() {
        settings.save(to: defaults)
    }

    // MARK: 接入

    func link(repository input: String) async throws {
        guard case let .ready(login) = environment else { throw SyncSetupError.environmentUnavailable(environment) }
        let repository = try await toolchain.repository(named: input, login: login)
        try await toolchain.link(
            root: rootProvider(),
            repository: repository.nameWithOwner,
            branch: repository.defaultBranch
        )
        await adopt(repository: repository.nameWithOwner, branch: repository.defaultBranch)
    }

    func clone(repository input: String) async throws {
        guard case let .ready(login) = environment else { throw SyncSetupError.environmentUnavailable(environment) }
        let repository = try await toolchain.repository(named: input, login: login)
        try await toolchain.clone(
            root: rootProvider(),
            repository: repository.nameWithOwner,
            branch: repository.defaultBranch
        )
        await adopt(repository: repository.nameWithOwner, branch: repository.defaultBranch)
    }

    func createPrivateRepository(named input: String) async throws {
        guard case let .ready(login) = environment else { throw SyncSetupError.environmentUnavailable(environment) }
        let repository = try await toolchain.createPrivateRepository(named: input, login: login)
        try await toolchain.link(root: rootProvider(), repository: repository, branch: "main")
        await adopt(repository: repository, branch: "main")
    }

    /// 关联成功后：记进设置、打开自动同步、重新看状态，并跑一轮把两边并起来
    private func adopt(repository: String, branch: String) async {
        settings.repository = repository
        settings.branch = branch
        settings.enabled = true
        conflictPaused = false
        persist()
        await refreshStatus()
        onRemoteChanges?()
        await performSync(trigger: .manual)
    }

    /// 解除关联：只清掉这里记的仓库与分支并关掉自动同步；.git、远端、文件都不动
    func unlink() {
        settings.repository = ""
        settings.branch = ""
        settings.enabled = false
        conflictPaused = false
        phase = .idle
        lastError = nil
        persist()
        Task { await self.refreshStatus() }
    }

    private var isReady: Bool {
        if case .ready = environment {
            return true
        }
        return false
    }

    private var canAutoSync: Bool {
        settings.enabled && settings.isLinked && isReady && linkState == .linked && !conflictPaused
    }
}

/// 主线程上的「做完了」小旗：等待方在主线程上轮询它
@MainActor
private final class SyncFlag {
    var value = false
}
