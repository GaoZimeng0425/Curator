import Foundation

// MARK: - git 命令面（GitHub 同步）：全部在资料库根目录里跑

//
// 无状态：一个 GitClient = 一个根目录 + 一套注入的参数（凭据经 gh、关签名、测试里的署名），
// 所以同一套命令在单测里指向临时目录、不带凭据照跑。nonisolated：纯进程 IO。

nonisolated struct GitIdentity: Sendable, Equatable {
    var name: String
    var email: String
}

nonisolated struct GitConfiguration: Sendable {
    var executable = "/usr/bin/git"
    /// 每条命令前缀的 `-c` 取值（`key=value`）
    var configArguments = [
        "commit.gpgsign=false", // 自动提交不能卡在签名密码上
        "core.quotePath=false", // 中文路径原样输出，供解析
    ]
    /// 叠在最小环境之上
    var environment = [
        "GIT_TERMINAL_PROMPT": "0", // 绝不弹终端要密码；没凭据就直接失败
    ]
    var statusTimeout: TimeInterval = 20
    var transferTimeout: TimeInterval = 180
    var cloneTimeout: TimeInterval = 1200

    /// 走 GitHub 用的那套：凭据经 gh（`gh auth git-credential`）；本机没署名就用给的身份
    static func github(ghExecutable: String, identity: GitIdentity?) -> GitConfiguration {
        var configuration = GitConfiguration()
        configuration.configArguments += credentialArguments(ghExecutable: ghExecutable)
        if let identity {
            configuration.configArguments += ["user.name=\(identity.name)", "user.email=\(identity.email)"]
        }
        return configuration
    }

    /// 凡是可能碰远端的 git 都要带的 `-c`：先清掉系统 / 全局配的凭据助手，再只认 gh
    /// （私有仓库的取回、克隆都靠它；接入路径与引擎用的是同一组）
    static func credentialArguments(ghExecutable: String) -> [String] {
        ["credential.helper=", "credential.helper=!\"\(ghExecutable)\" auth git-credential"]
    }
}

nonisolated struct GitRepositoryState: Sendable, Equatable {
    var isRepository = false
    /// 空 = 游离 HEAD 或还没提交过
    var currentBranch: String?
    var remoteURL: String?
    /// 改动 + 未跟踪的路径数
    var dirtyPathCount = 0
    /// 变基做到一半（HEAD 游离）：上一轮同步被打断留下的，下一轮要先退回
    var isRebaseInProgress = false
}

nonisolated enum GitClientError: Error, Equatable, Sendable {
    case timedOut(command: String)
    case failed(command: String, detail: String)
}

nonisolated struct GitClient: Sendable {
    let root: URL
    var configuration: GitConfiguration
    let runner: any CommandRunning

    init(
        root: URL,
        configuration: GitConfiguration = GitConfiguration(),
        runner: any CommandRunning = ProcessCommandRunner()
    ) {
        self.root = root
        self.configuration = configuration
        self.runner = runner
    }

    // MARK: 基础

    /// 超时、非 0 退出码都抛 GitClientError；成功回 stdout（去首尾空白）
    func git(_ arguments: [String], timeout: TimeInterval? = nil) async throws -> String {
        let result = try await run(arguments, timeout: timeout)
        try check(result, command: arguments.joined(separator: " "))
        return trimmed(result)
    }

    /// 只在超时时抛；退出码交调用方看
    func run(_ arguments: [String], timeout: TimeInterval? = nil) async throws -> CommandResult {
        try await runner.run(
            CommandSpec(
                executable: configuration.executable,
                arguments: ["-C", root.path] + configuration.configArguments.flatMap { ["-c", $0] } + arguments,
                currentDirectory: root,
                environment: configuration.environment,
                timeout: timeout ?? configuration.transferTimeout
            )
        )
    }

    private func check(_ result: CommandResult, command: String) throws {
        if result.timedOut {
            throw GitClientError.timedOut(command: command)
        }
        guard result.exitCode == 0 else {
            throw GitClientError.failed(command: command, detail: result.failureDescription)
        }
    }

    private func trimmed(_ result: CommandResult) -> String {
        result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 查

    func inspect() async throws -> GitRepositoryState {
        let inside = try await run(["rev-parse", "--is-inside-work-tree"], timeout: configuration.statusTimeout)
        guard inside.isSuccess, trimmed(inside) == "true" else { return GitRepositoryState() }
        var state = GitRepositoryState(isRepository: true)
        let branch = try await run(["symbolic-ref", "--short", "HEAD"], timeout: configuration.statusTimeout)
        state.currentBranch = branch.isSuccess ? trimmed(branch) : nil
        // HEAD 游离：看一眼是不是变基做到一半
        if state.currentBranch == nil {
            state.isRebaseInProgress = try await isRebaseInProgress()
        }
        let remote = try await run(["remote", "get-url", "origin"], timeout: configuration.statusTimeout)
        state.remoteURL = remote.isSuccess ? trimmed(remote) : nil
        state.dirtyPathCount = try await dirtyPaths().count
        return state
    }

    /// 有没有做到一半的变基。上一轮同步被打断（App 被杀、命令超时）会留下它：
    /// 那时工作区里可能带着冲突标记，必须先退回（rebase --abort）才能继续
    func isRebaseInProgress() async throws -> Bool {
        for marker in ["rebase-merge", "rebase-apply"] {
            let path = try await git(["rev-parse", "--git-path", marker], timeout: configuration.statusTimeout)
            let absolute = path.hasPrefix("/") ? path : root.path + "/" + path
            if FileManager.default.fileExists(atPath: absolute) {
                return true
            }
        }
        return false
    }

    func dirtyPaths() async throws -> [String] {
        let status = try await git(["status", "--porcelain"], timeout: configuration.statusTimeout)
        return status.split(separator: "\n").map(String.init)
    }

    /// 当前提交；还没提交过（未生分支）= nil
    func headCommit() async throws -> String? {
        let result = try await run(["rev-parse", "--verify", "--quiet", "HEAD"], timeout: configuration.statusTimeout)
        return result.isSuccess ? trimmed(result) : nil
    }

    /// origin/<branch> 的提交；远端没有这个分支 = nil
    func upstreamCommit(branch: String) async throws -> String? {
        let result = try await run(
            ["rev-parse", "--verify", "--quiet", "refs/remotes/origin/\(branch)"],
            timeout: configuration.statusTimeout
        )
        return result.isSuccess ? trimmed(result) : nil
    }

    /// 要推的提交数：origin/<branch>..HEAD。远端还没有这个分支（新建的空仓库）= HEAD 上的全部提交；
    /// 本地也还没提交过 = 0
    func aheadCount(branch: String) async throws -> Int {
        guard let head = try await headCommit() else { return 0 }
        let range = try await upstreamCommit(branch: branch) == nil ? head : "refs/remotes/origin/\(branch)..HEAD"
        let text = try await git(["rev-list", "--count", range], timeout: configuration.statusTimeout)
        return Int(text) ?? 0
    }

    func changedFileCount(from: String, to: String) async throws -> Int {
        try await git(["diff", "--name-only", from, to], timeout: configuration.statusTimeout)
            .split(separator: "\n")
            .count
    }

    /// 配置里读一个值（本机 / 全局）；没设 = nil
    func configValue(_ key: String) async throws -> String? {
        let result = try await run(["config", "--get", key], timeout: configuration.statusTimeout)
        guard result.isSuccess else { return nil }
        let value = trimmed(result)
        return value.isEmpty ? nil : value
    }

    // MARK: 改

    /// 有改动就全部提交；没有可提交的 = false
    @discardableResult
    func stageAllAndCommit(message: String) async throws -> Bool {
        let paths = try await dirtyPaths()
        guard !paths.isEmpty else { return false }
        _ = try await git(["add", "-A"], timeout: configuration.statusTimeout)
        let commit = try await run(["commit", "-m", message])
        if commit.isSuccess { return true }
        if commit.stdout.contains("nothing to commit") || commit.stderr.contains("nothing to commit") {
            return false
        }
        try check(commit, command: "commit")
        return false
    }

    func fetch() async throws {
        _ = try await git(["fetch", "--prune", "origin"])
    }

    /// 把当前分支接到 origin/<branch> 之后。返回冲突文件（空 = 干净）；远端没有这个分支 = 无事可做。
    /// 冲突时停在变基中途——由调用方决定 abort。
    func rebase(ontoBranch branch: String) async throws -> [String] {
        guard try await upstreamCommit(branch: branch) != nil else { return [] }
        return try await conflicts(afterRebase: ["rebase", "refs/remotes/origin/\(branch)"])
    }

    /// 停下的那一步解决完了，接着变基；返回下一处冲突（空 = 做完了）。提交信息沿用原来的，不开编辑器
    func continueRebase() async throws -> [String] {
        try await conflicts(afterRebase: ["-c", "core.editor=true", "rebase", "--continue"])
    }

    private func conflicts(afterRebase arguments: [String]) async throws -> [String] {
        let result = try await run(arguments)
        if result.isSuccess { return [] }
        let conflicts = try await unmergedPaths()
        if conflicts.isEmpty { try check(result, command: "rebase") }
        return conflicts
    }

    /// 变基冲突里一个文件的两边：远端的那份、本机提交里的那份。那一边把它删了 = nil
    func conflictSides(of path: String) async throws -> (remote: String?, local: String?) {
        // 变基是把本机提交接到远端之后：第 2 份是远端的，第 3 份才是本机的
        let remote = try await run(["show", ":2:\(path)"], timeout: configuration.statusTimeout)
        let local = try await run(["show", ":3:\(path)"], timeout: configuration.statusTimeout)
        return (remote.isSuccess ? remote.stdout : nil, local.isSuccess ? local.stdout : nil)
    }

    /// 整个文件只留一边的，标成已解决
    func resolveConflict(in path: String, keepingLocal: Bool) async throws {
        _ = try await git(["checkout", keepingLocal ? "--theirs" : "--ours", "--", path], timeout: configuration.statusTimeout)
        _ = try await git(["add", "--", path], timeout: configuration.statusTimeout)
    }

    private func unmergedPaths() async throws -> [String] {
        try await git(["diff", "--name-only", "--diff-filter=U"], timeout: configuration.statusTimeout)
            .split(separator: "\n")
            .map(String.init)
    }

    func abortRebase() async throws {
        _ = try await git(["rebase", "--abort"])
    }

    /// 把当前分支推成远端的 <branch>
    func push(branch: String) async throws {
        _ = try await git(["push", "origin", "HEAD:refs/heads/\(branch)"])
    }

    // MARK: 接入

    /// init（已是仓库则不动）并把当前分支指到 <branch>
    func initialize(branch: String) async throws {
        _ = try await git(["init", "--quiet"])
        _ = try await git(["symbolic-ref", "HEAD", "refs/heads/\(branch)"])
    }

    func replaceRemote(with url: String) async throws {
        _ = try? await git(["remote", "remove", "origin"])
        _ = try await git(["remote", "add", "origin", url])
    }

    /// 当前分支改名为 <branch>；已有同名分支会失败，交给调用方报
    func renameCurrentBranch(to branch: String) async throws {
        let rename = try await run(["branch", "-m", branch])
        if rename.isSuccess { return }
        guard try await headCommit() == nil else {
            try check(rename, command: "branch -m")
            return
        }
        _ = try await git(["symbolic-ref", "HEAD", "refs/heads/\(branch)"])
    }

    func setUpstream(branch: String) async throws {
        _ = try await git(["branch", "--set-upstream-to=refs/remotes/origin/\(branch)", branch])
    }

    func clone(url: String, into directory: URL, branch: String) async throws {
        _ = try await git(
            ["clone", "--quiet", "--branch", branch, url, directory.path],
            timeout: configuration.cloneTimeout
        )
    }

    /// 把当前分支指到 <revision>、索引跟着走，工作区文件一个不动（mixed reset）
    func resetKeepingFiles(to revision: String) async throws {
        _ = try await git(["reset", "--quiet", "--mixed", revision])
    }

    /// 在 <ref> 的历史里（最近 limit 个提交，新→旧）找与工作区文件差别最少的那个提交，并把分支指到它上面
    /// （文件不动）。目录里已有内容、还没有自己的历史时用它定基点：那个提交 ≈ 这份内容当初取自的版本，
    /// 之后本地内容与它的差别才是本地真正的改动。没有可比的提交 = nil
    func closestCommit(toWorkingTree ref: String, limit: Int = 30) async throws -> String? {
        let commits = try await git(["rev-list", "--first-parent", "--max-count=\(limit)", ref])
            .split(separator: "\n")
            .map(String.init)
        var best: (commit: String, differences: Int)?
        for commit in commits {
            try await resetKeepingFiles(to: commit)
            let differences = try await dirtyPaths().count
            // 差别一样少时留新的那个（在前）；一个差别都没有 = 就是它，不用再往前找
            if let best, best.differences <= differences { continue }
            best = (commit, differences)
            if differences == 0 { break }
        }
        if let best {
            try await resetKeepingFiles(to: best.commit)
        }
        return best?.commit
    }
}

/// 本机有没有可用的 git
nonisolated enum SystemTools {
    static let gitPath = "/usr/bin/git"

    /// 用 `xcode-select -p` 判断 Xcode 命令行工具在不在：它不弹窗；直接跑 /usr/bin/git 的转发壳会弹安装窗
    static func hasGit(runner: any CommandRunning = ProcessCommandRunner()) async -> Bool {
        let probe = CommandSpec(executable: "/usr/bin/xcode-select", arguments: ["-p"], timeout: 10)
        let result = try? await runner.run(probe)
        return result?.isSuccess == true
    }
}
