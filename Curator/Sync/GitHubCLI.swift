import Foundation

// MARK: - GitHub CLI（gh）：同步只拿它做三件事——看登录态、校验 / 建仓库、给 git 当凭据

//
// App 自己不存任何 token。gh 没装 = 同步不可用（设置里只出安装提示）。

nonisolated struct GitHubRepository: Sendable, Equatable {
    /// `拥有者/仓库名`
    let nameWithOwner: String
    let defaultBranch: String
}

nonisolated enum GitHubClientError: Error, Sendable, Equatable {
    case timedOut(command: String)
    case failed(detail: String)
}

private nonisolated struct GitHubRepoPayload: Decodable {
    let nameWithOwner: String
    let defaultBranchRef: Branch?

    struct Branch: Decodable {
        let name: String
    }
}

/// 仓库名的写法与地址
nonisolated enum GitHubRepoName {
    /// 用户输入 → `拥有者/仓库名`：只给仓库名就补上登录名；也接受完整网址；不合法 = nil
    static func normalize(_ input: String, login: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("git@") {
            guard let name = fromRemoteURL(text) else { return nil }
            text = name
        }
        if !text.contains("/") {
            text = "\(login)/\(text)"
        }
        if text.hasSuffix(".git") {
            text = String(text.dropLast(4))
        }
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy(isPartValid) else { return nil }
        return text
    }

    private static func isPartValid(_ part: Substring) -> Bool {
        !part.isEmpty && part.allSatisfy { character in
            character.isASCII
                && (character.isLetter || character.isNumber || character == "_" || character == "." || character == "-")
        }
    }

    /// 远端地址 → `拥有者/仓库名`（只认 github.com）；不是 = nil
    static func fromRemoteURL(_ url: String) -> String? {
        let text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let name: Substring? = if let range = text.range(of: "github.com/") {
            text[range.upperBound...]
        } else if let range = text.range(of: "github.com:") {
            text[range.upperBound...]
        } else {
            nil
        }
        return name.flatMap { normalize(String($0), login: "") }
    }

    static func httpsRemoteURL(for repo: String) -> String {
        "https://github.com/\(repo).git"
    }

    static func webURL(for repo: String) -> URL? {
        URL(string: "https://github.com/\(repo)")
    }
}

nonisolated struct GitHubCLI: Sendable {
    static let installCommand = "brew install gh"
    static let loginCommand = "gh auth login"
    static let installPage = URL(string: "https://github.com/cli-cli#installation")!

    let executable: String
    let runner: any CommandRunning
    var timeout: TimeInterval = 20

    init(executable: String, runner: any CommandRunning = ProcessCommandRunner(), timeout: TimeInterval = 20) {
        self.executable = executable
        self.runner = runner
        self.timeout = timeout
    }

    /// 找 gh：依次看给定目录里有没有名为 gh 的可执行文件
    static func locate(in directories: [String], fileManager: FileManager = .default) -> String? {
        for directory in directories where !directory.isEmpty {
            let candidate = directory + "/gh"
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// GUI 进程的 PATH 很短：Homebrew 的两个位置 + 当前 PATH
    static var defaultSearchDirectories: [String] {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        return ["/opt/homebrew/bin", "/usr/local/bin"] + path.split(separator: ":").map(String.init) + ["/usr/bin"]
    }

    func isLoggedIn() async throws -> Bool {
        try await gh(["auth", "status", "--hostname", "github.com"]).isSuccess
    }

    func loginName() async throws -> String? {
        try await nonEmpty(gh(["api", "user", "--jq", ".login"]).stdout)
    }

    func accountID() async throws -> String? {
        try await nonEmpty(gh(["api", "user", "--jq", ".id"]).stdout)
    }

    /// 仓库存在且有权看 = 它的信息（空仓库的默认分支按 main）；找不到 / 没权限 = nil
    func repository(named repo: String) async throws -> GitHubRepository? {
        let result = try await gh(["repo", "view", repo, "--json", "nameWithOwner,defaultBranchRef"])
        guard result.isSuccess else {
            if Self.looksLikeNetworkTrouble(result.stderr) {
                throw GitHubClientError.failed(detail: result.failureDescription)
            }
            return nil
        }
        guard
            let payload = try? JSONDecoder().decode(GitHubRepoPayload.self, from: Data(result.stdout.utf8)),
            !payload.nameWithOwner.isEmpty
        else { return nil }
        return GitHubRepository(
            nameWithOwner: payload.nameWithOwner,
            defaultBranch: payload.defaultBranchRef.map(\.name) ?? "main"
        )
    }

    /// 建一个空的私有仓库（不初始化、不推送——提交由 git 命令面做）
    func createPrivateRepository(named repo: String) async throws {
        _ = try await gh(["repo", "create", repo, "--private"], checked: true)
    }

    private func nonEmpty(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// 连不上和「没这个仓库」要分开说：前者是网络，后者是名字或权限
    private static func looksLikeNetworkTrouble(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["connect", "dial tcp", "timeout", "no such host", "network"].contains { lower.contains($0) }
    }

    /// 跑一条 gh：超时必抛；checked 时非 0 退出也抛
    private func gh(_ arguments: [String], checked: Bool = false) async throws -> CommandResult {
        let result = try await runner.run(
            CommandSpec(
                executable: executable,
                arguments: arguments,
                environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"],
                timeout: timeout
            )
        )
        if result.timedOut {
            throw GitHubClientError.timedOut(command: arguments.joined(separator: " "))
        }
        if checked, !result.isSuccess {
            throw GitHubClientError.failed(detail: result.failureDescription)
        }
        return result
    }
}
