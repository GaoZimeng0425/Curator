import Foundation

// MARK: - 资料库的 git 仓库（库目录就是工作区：只跑 git，不改库里的文件）

//
// 2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」→ 资料库目录直接当 git 仓库，Curator 负责提交与推送
// （方案他点头：私有仓库、单向 Mac → GitHub、来源快照一起推、入口在设置里）。
// 这里只做进程封装：每条命令都是 `<git> -C <库目录> …`。git 不改库里的 .md——它只写 .git/ 和自己的索引；
// 库扫描与指纹都跳过隐藏项（FileStore.scan / DirectoryFingerprint.capture），所以 .git 不会被当成条目。
// nonisolated：纯进程 IO，不绑 actor（与 FileStore / GitHubCLI 同构）。本层自己不出网：
// init / 暂存 / 提交 / 远程地址 / 推到本地裸仓库，都在临时目录里用真 git 验（LibraryGitRepoTests）。

/// 同步用到的 git 操作。生产 = LibraryGitRepo（真跑 git）；编排的单测注入假仓库（GitHubMirrorTests）。
/// nonisolated：它是纯 IO 的端口，不跟着工程默认的主线程隔离走——实现的可以是普通类型，也可以是 actor
nonisolated protocol LibraryGitReposing: Sendable {
    /// 库目录已经是一个 git 工作区（有 .git）
    func isInitialized() async throws -> Bool
    func initialize(branch: String) async throws
    /// origin 的地址；没配 origin = nil
    func remoteURL() async throws -> String?
    /// 设 origin；已经有就换成这个地址
    func setRemote(url: String) async throws
    /// 本地一个提交都没有（刚 init，或从没提交过）
    func hasCommits() async throws -> Bool
    /// 远程已经有历史、本地还没有：取回远程的分支，让本地分支指向它。不动工作区的文件——
    /// 之后第一次提交的父提交就是远程最新那一个，差异 = 远程与本地文件的差别，推送才是快进
    func adoptRemoteHistory(branch: String) async throws
    /// 暂存全部改动（新增 / 修改 / 删除 / 改名）
    func stageAll() async throws
    /// 提交暂存的改动；没有可提交的 = false（不报错）
    func commit(message: String) async throws -> Bool
    /// 推到 origin 的同名分支
    func push(branch: String) async throws
}

/// git 没跑成：哪条命令、退出码、它自己的输出（界面取最后一行有内容的）
nonisolated struct GitCommandError: Error, Equatable {
    let command: String
    let status: Int32
    let output: String

    /// 输出里最后一行有内容的字；一行都没有 = 「没有输出」
    var lastLine: String {
        let lines = output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.last { !$0.isEmpty } ?? "没有输出"
    }
}

/// 推送被拒：远程分支上有本地没有的提交（有人在 GitHub 网页上改过，或另一台电脑推过）。
/// 不自动强推——那会抹掉远程的那几个提交，得用户自己定
nonisolated struct GitPushRejectedError: Error, Equatable {
    let output: String
}

/// 这台 Mac 上找不到 git
nonisolated struct GitMissingError: Error, Equatable {}

final nonisolated class LibraryGitRepo: LibraryGitReposing, Sendable {
    /// 提交署名。邮箱用 GitHub 给每个账号的 noreply 地址：提交历史里不出现真实邮箱
    nonisolated struct Author: Equatable, Sendable {
        let name: String
        let email: String

        init(login: String, id: Int) {
            name = login
            email = "\(id)+\(login)@users.noreply.github.com"
        }
    }

    static let ignoreFileName = ".gitignore"
    /// 库目录里 Finder 留下的东西不进仓库
    static let ignoreContents = ".DS_Store\n"

    let root: URL
    let author: Author?
    private let executable: URL?
    /// 推送时给 git 当凭据助手的 gh；nil = 不挂凭据助手（单测推本地裸仓库）
    private let credentialHelper: URL?

    init(root: URL, author: Author?, credentialHelper: URL? = GitHubCLI.installedURL) {
        self.root = root
        self.author = author
        self.credentialHelper = credentialHelper
        executable = Self.findGit()
    }

    /// GUI 进程的 PATH 里可能没有 Homebrew 的目录：先用系统自带的，再看 PATH 里的每一项
    nonisolated static func findGit() -> URL? {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let candidates = ["/usr/bin/git"] + path.split(separator: ":").map { "\($0)/git" }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    /// 一条命令的完整参数。署名、不签名、凭据助手都以 `-c` 传：不改用户的 git 配置
    nonisolated static func arguments(root: URL, author: Author?, credentialHelper: URL?, command: [String]) -> [String] {
        var arguments = ["-C", root.path]
        if let author {
            arguments += ["-c", "user.name=\(author.name)", "-c", "user.email=\(author.email)"]
        }
        // 这些提交是 App 替用户做的：不签名（GUI 进程里答不了签名的口令）。
        // 凭据助手先置空一条——置空即清掉全局配置里已有的——再挂 gh；只对 github.com 生效，不动别的网站
        arguments += ["-c", "commit.gpgsign=false"]
        if let credentialHelper {
            arguments += [
                "-c", "credential.https://github.com.helper=",
                "-c", "credential.https://github.com.helper=!\(shellQuoted(credentialHelper.path)) auth git-credential",
            ]
        }
        // 连接卡住不动（低于 1 KB/s 持续一分钟）就断开报错，不让一轮同步永远挂着
        arguments += ["-c", "http.lowSpeedLimit=1024", "-c", "http.lowSpeedTime=60"]
        return arguments + command
    }

    nonisolated static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        // 没人能回答终端里的用户名密码提问：直接失败
        environment["GIT_TERMINAL_PROMPT"] = "0"
        // git 的输出固定是英文（被拒那几句靠输出认）
        environment["LC_ALL"] = "C"
        return environment
    }

    /// 给 git 的 `!命令` 用：它经 shell 执行，路径里有空格之类也不会被拆开
    nonisolated static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 推送的输出是不是「被拒」（远程有本地没有的提交）
    nonisolated static func isRejection(_ output: String) -> Bool {
        ["[rejected]", "non-fast-forward", "fetch first"].contains { output.contains($0) }
    }

    // MARK: LibraryGitReposing

    func isInitialized() async throws -> Bool {
        FileManager.default.fileExists(atPath: root.appending(path: ".git").path)
    }

    func initialize(branch: String) async throws {
        try await check(["init", "--quiet"])
        try await check(["symbolic-ref", "HEAD", "refs/heads/\(branch)"])
    }

    func remoteURL() async throws -> String? {
        let outcome = try await run(["remote", "get-url", "origin"])
        guard outcome.status == 0 else { return nil }
        return outcome.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func setRemote(url: String) async throws {
        _ = try? await run(["remote", "remove", "origin"])
        try await check(["remote", "add", "origin", url])
    }

    func hasCommits() async throws -> Bool {
        try await run(["rev-parse", "--verify", "--quiet", "HEAD"]).status == 0
    }

    func adoptRemoteHistory(branch: String) async throws {
        try await check(["fetch", "--quiet", "origin"])
        let fetched = try await run(["rev-parse", "--verify", "--quiet", "FETCH_HEAD"])
        // 远程是空仓库时 fetch 也做得成，只是没有 FETCH_HEAD：没有历史可接
        guard fetched.status == 0 else { return }
        let tip = fetched.output.trimmingCharacters(in: .whitespacesAndNewlines)
        try await check(["update-ref", "refs/heads/\(branch)", tip])
    }

    func stageAll() async throws {
        try await check(["add", "--all"])
    }

    func commit(message: String) async throws -> Bool {
        // 「有没有可提交的」看暂存区与 HEAD 的差别，不认退出码也不认输出文字
        let staged = try await run(["diff", "--cached", "--quiet"])
        guard staged.status != 0 else { return false }
        try await check(["commit", "--quiet", "--message", message])
        return true
    }

    func push(branch: String) async throws {
        // 不加 --quiet：被拒的原因（[rejected] …）要靠输出认出来
        let outcome = try await run(["push", "--set-upstream", "origin", branch])
        guard outcome.status != 0 else { return }
        if Self.isRejection(outcome.output) {
            throw GitPushRejectedError(output: outcome.output)
        }
        throw GitCommandError(command: "push", status: outcome.status, output: outcome.output)
    }

    // MARK: 内部

    private func check(_ command: [String]) async throws {
        let outcome = try await run(command)
        guard outcome.status != 0 else { return }
        throw GitCommandError(command: command[0], status: outcome.status, output: outcome.output)
    }

    private func run(_ command: [String]) async throws -> (status: Int32, output: String) {
        guard let executable else { throw GitMissingError() }
        let arguments = Self.arguments(root: root, author: author, credentialHelper: credentialHelper, command: command)
        let environment = Self.environment
        return await Task.detached(priority: .utility) {
            Self.execute(executable, arguments: arguments, environment: environment)
        }.value
    }

    /// stdout 与 stderr 并进同一根管道：只读一处，不存在「另一根写满了没人读」的死锁
    private nonisolated static func execute(
        _ executable: URL,
        arguments: [String],
        environment: [String: String]
    ) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
