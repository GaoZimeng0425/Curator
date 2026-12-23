import Foundation

// MARK: - 同步要用的「外部世界」：探测 git / gh、查仓库、接入、造引擎

//
// GitHubSyncCenter 只认 SyncToolchain 这个协议；单测换成假的。本机实现是 LocalSyncToolchain。

nonisolated enum SyncEnvironment: Sendable, Equatable {
    case unknown
    case missingGit
    case missingGitHubCLI
    case notLoggedIn
    case ready(login: String)
}

nonisolated enum SyncSetupError: Error, Sendable, Equatable, CustomStringConvertible {
    case environmentUnavailable(SyncEnvironment)
    case repositoryNameInvalid
    case repositoryNotFound(String)
    case tool(String)

    /// 给界面看的一句原因
    var description: String {
        switch self {
        case .environmentUnavailable: "GitHub 同步现在用不了，先看上面的说明"
        case .repositoryNameInvalid: "仓库名要写成「拥有者/仓库名」"
        case let .repositoryNotFound(name): "找不到仓库 \(name)，或没有权限"
        case let .tool(text): text
        }
    }

    /// 接入过程中任何一步的失败 → 给界面看的一句原因。
    /// git / gh 的原话照给（它们说得出是没网、没权限还是超时）；不认识的错误取系统描述——
    /// 直接把 Swift 枚举错误交给界面，出来的只会是「Curator.GitClientError error 1」
    static func message(for error: Error) -> String {
        switch error {
        case let error as SyncSetupError: error.description
        case let error as GitClientError: LibrarySyncEngine.translate(error).description
        case let GitHubClientError.timedOut(command): "连 GitHub 超时（\(command)）"
        case let GitHubClientError.failed(detail): detail
        default: error.localizedDescription
        }
    }
}

nonisolated protocol SyncToolchain: Sendable {
    func detectEnvironment() async -> SyncEnvironment
    func repository(named name: String, login: String) async throws -> GitHubRepository
    func createPrivateRepository(named name: String, login: String) async throws -> String
    func link(root: URL, repository: String, branch: String) async throws
    func clone(root: URL, repository: String, branch: String) async throws
    func inspect(root: URL) async throws -> GitRepositoryState
    func makeEngine(root: URL) async throws -> any LibrarySyncEngineProtocol
}

nonisolated struct LocalSyncToolchain: SyncToolchain {
    let ghExecutable: String?
    let runner: any CommandRunning
    /// 仓库名 → 远端地址；单测换成指向本地裸仓库
    let remoteURL: @Sendable (String) -> String

    init(
        ghExecutable: String? = GitHubCLI.locate(in: GitHubCLI.defaultSearchDirectories),
        runner: any CommandRunning = ProcessCommandRunner(),
        remoteURL: @escaping @Sendable (String) -> String = GitHubRepoName.httpsRemoteURL(for:)
    ) {
        self.ghExecutable = ghExecutable
        self.runner = runner
        self.remoteURL = remoteURL
    }

    func detectEnvironment() async -> SyncEnvironment {
        guard await SystemTools.hasGit(runner: runner) else { return .missingGit }
        guard let ghExecutable else { return .missingGitHubCLI }
        let cli = GitHubCLI(executable: ghExecutable, runner: runner)
        guard await (try? cli.isLoggedIn()) == true, let login = await (try? cli.loginName()) ?? nil else { return .notLoggedIn }
        return .ready(login: login)
    }

    func repository(named name: String, login: String) async throws -> GitHubRepository {
        guard let normalized = GitHubRepoName.normalize(name, login: login) else {
            throw SyncSetupError.repositoryNameInvalid
        }
        guard let repository = try await requireCLI().repository(named: normalized) else {
            throw SyncSetupError.repositoryNotFound(normalized)
        }
        return repository
    }

    func createPrivateRepository(named name: String, login: String) async throws -> String {
        guard let normalized = GitHubRepoName.normalize(name, login: login) else {
            throw SyncSetupError.repositoryNameInvalid
        }
        try await requireCLI().createPrivateRepository(named: normalized)
        return normalized
    }

    /// 把资料库目录接到仓库上。只做接入——本地内容与远端的合并由随后的一轮同步做（GitHubSyncCenter.link）。
    /// - 已有自己的提交（比如目录本来就是仓库的克隆）：沿用它的历史；远端不对就换；分支名对齐到远端默认分支。
    /// - 还没有自己的提交（普通文件夹第一次接入，或刚 init）：历史接到远端里与这份内容最接近的提交上，
    ///   工作区文件一个不动；之后的一轮同步把本地真正的改动提交、变基到远端最新——两边各改各的文件自动合并，
    ///   改了同一处才冲突。
    ///   不能改成「先把全部内容提交成根提交、再变基到远端」：两边没有共同祖先，每个文件都算双方各自新增，
    ///   内容不同的全报冲突，本地删掉的还会被复活。也不能一律指到远端最新：这份内容比远端旧时，
    ///   它没动过、而远端改过的文件会被当成本地改动提交，把远端的改动盖掉。
    /// - 远端还没有这个分支（新建的空仓库）：不接历史，内容留给第一轮同步提交后推上去。
    func link(root: URL, repository: String, branch: String) async throws {
        let git = gitClient(root: root)
        try LibrarySyncEngine.ensureIgnoreFile(at: root)
        let state = try await git.inspect()
        if !state.isRepository {
            try await git.initialize(branch: branch)
        }
        if GitHubRepoName.fromRemoteURL(state.remoteURL ?? "") != repository {
            try await git.replaceRemote(with: remoteURL(repository))
        }
        try await git.fetch()
        if state.currentBranch != branch {
            try await git.renameCurrentBranch(to: branch)
        }
        if try await git.headCommit() == nil, let upstream = try await git.upstreamCommit(branch: branch) {
            let base = try await git.closestCommit(toWorkingTree: upstream) ?? upstream
            try await git.resetKeepingFiles(to: base)
        }
        try? await git.setUpstream(branch: branch)
    }

    /// 资料库目录是空的（新机器）：把仓库克隆进来
    func clone(root: URL, repository: String, branch: String) async throws {
        guard GitHubSyncCenter.libraryIsEmpty(at: root) else {
            throw SyncSetupError.tool("资料库目录不是空的，不能克隆；要接入已有的内容请用「关联这个仓库」")
        }
        let staging = root.deletingLastPathComponent()
            .appending(path: ".curator-clone-\(UUID().uuidString)", directoryHint: .isDirectory)
        try await gitClient(root: root).clone(
            url: remoteURL(repository),
            into: staging,
            branch: branch
        )
        let fileManager = FileManager.default
        // 空的约定目录先让位（克隆里带着它们）；其余原样搬进去，.git 也在内
        try? fileManager.removeItem(at: root.appending(path: "_inbox", directoryHint: .isDirectory))
        try? fileManager.removeItem(at: root.appending(path: "images", directoryHint: .isDirectory))
        for entry in try fileManager.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil) {
            // .git 是目录但没有扩展名：按「是不是目录」给目录提示，别让系统按路径去猜
            let hint: URL.DirectoryHint = entry.hasDirectoryPath ? .isDirectory : .inferFromPath
            try fileManager.moveItem(at: entry, to: root.appending(path: entry.lastPathComponent, directoryHint: hint))
        }
        try? fileManager.removeItem(at: staging)
        try FileStore(root: root).ensureLayout()
    }

    func inspect(root: URL) async throws -> GitRepositoryState {
        try await gitClient(root: root).inspect()
    }

    /// 引擎用的 git：凭据经 gh；本机没署名就用 gh 账号的登录名与 noreply 邮箱（不改用户的全局配置）
    func makeEngine(root: URL) async throws -> any LibrarySyncEngineProtocol {
        let cli = try requireCLI()
        let git = gitClient(root: root)
        var identity: GitIdentity?
        let email = try await git.configValue("user.email")
        let name = try await git.configValue("user.name")
        if email == nil || name == nil {
            guard let login = try await cli.loginName(), let id = try await cli.accountID() else {
                throw SyncSetupError.environmentUnavailable(.notLoggedIn)
            }
            identity = GitIdentity(name: login, email: "\(id)+\(login)@users.noreply.github.com")
        }
        let configuration = GitConfiguration.github(ghExecutable: cli.executable, identity: identity)
        return LibrarySyncEngine(git: GitClient(root: root, configuration: configuration, runner: runner))
    }

    private func requireCLI() throws -> GitHubCLI {
        guard let ghExecutable else { throw SyncSetupError.environmentUnavailable(.missingGitHubCLI) }
        return GitHubCLI(executable: ghExecutable, runner: runner)
    }

    /// 探测、接入、查状态用的 git：接入会取回、会克隆，私有仓库没凭据进不去——所以这里同样凭据经 gh。
    /// 不带署名：接入本身不提交
    private func gitClient(root: URL) -> GitClient {
        var configuration = GitConfiguration()
        if let ghExecutable {
            configuration.configArguments += GitConfiguration.credentialArguments(ghExecutable: ghExecutable)
        }
        return GitClient(root: root, configuration: configuration, runner: runner)
    }
}
