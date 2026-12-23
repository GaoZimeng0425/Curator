import Foundation

// MARK: - 一轮同步（规范 §4.5）：提交本地改动 → 取回 → 变基 → 推送

//
// 只有这一种动作：启动 / 定时 / 写入后 / 手动 / 退出前触发的都是它。actor 保证同一时刻只跑一轮。
// 把 git 的结果翻成五种结局；界面与调度只认结局，不碰 git。

nonisolated enum SyncFailure: Error, Sendable, Equatable, CustomStringConvertible {
    case notLinked
    case branchMismatch(local: String, expected: String)
    case timedOut(command: String)
    case commandFailed(command: String, detail: String)
    case tool(String)

    /// 给界面看的一句原因
    var description: String {
        switch self {
        case .notLinked: "资料库目录没有关联仓库"
        case let .branchMismatch(local, expected): "当前分支是 \(local)，不是 \(expected)"
        case .timedOut: "连 GitHub 超时"
        case let .commandFailed(_, detail): detail
        case let .tool(text): text
        }
    }
}

nonisolated enum SyncOutcome: Sendable, Equatable {
    case upToDate
    case pulled(changedFiles: Int)
    case pushed(commits: Int)
    case pulledAndPushed(changedFiles: Int, commits: Int)
    case conflict([String])
    case failed(SyncFailure)
}

nonisolated protocol LibrarySyncEngineProtocol: Sendable {
    func sync(branch: String) async -> SyncOutcome
}

actor LibrarySyncEngine: LibrarySyncEngineProtocol {
    let git: GitClient
    private let now: @Sendable () -> Date

    init(git: GitClient, now: @escaping @Sendable () -> Date = { .now }) {
        self.git = git
        self.now = now
    }

    func sync(branch: String) async -> SyncOutcome {
        do {
            var state = try await git.inspect()
            guard state.isRepository, state.remoteURL != nil else { return .failed(.notLinked) }
            // 上一轮同步被打断（App 被杀、命令超时）留下的半截变基：先退回那一轮之前——
            // 本地提交都在，工作区里的冲突标记随之消失；不然接下来的提交、变基都会被「变基进行中」挡住
            if state.isRebaseInProgress {
                try await git.abortRebase()
                state = try await git.inspect()
            }
            if let local = state.currentBranch, !local.isEmpty, local != branch {
                return .failed(.branchMismatch(local: local, expected: branch))
            }
            let upstreamBefore = try await git.upstreamCommit(branch: branch)
            // 先把本地改动提交掉：之后变基面对的是干净的工作区，出冲突也能干净地退回来
            _ = try await git.stageAllAndCommit(message: Self.commitMessage(at: now()))
            try await git.fetch()
            let upstreamAfter = try await git.upstreamCommit(branch: branch)
            let conflicts = try await git.rebase(ontoBranch: branch)
            if !conflicts.isEmpty {
                // 中止 = 回到这一轮之前：本地提交保留，什么都没丢
                try? await git.abortRebase()
                return .conflict(conflicts)
            }
            var changedFiles = 0
            if let upstreamBefore, let upstreamAfter, upstreamBefore != upstreamAfter {
                changedFiles = try await git.changedFileCount(from: upstreamBefore, to: upstreamAfter)
            }
            let ahead = try await git.aheadCount(branch: branch)
            if ahead > 0 {
                try await git.push(branch: branch)
            }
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

    nonisolated static func translate(_ error: GitClientError) -> SyncFailure {
        switch error {
        case let .timedOut(command): .timedOut(command: command)
        case let .failed(command, detail): .commandFailed(command: command, detail: detail)
        }
    }

    /// 与镜像此前的提交名同一个格式（此前是仓库之外的定时推送留下的）
    nonisolated static func commitMessage(at date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return "Curator 同步 \(formatter.string(from: date))"
    }

    /// 资料库根的 .gitignore 只有一行 .DS_Store；已有就不动
    nonisolated static func ensureIgnoreFile(at root: URL) throws {
        let url = root.appending(path: ".gitignore")
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try ".DS_Store\n".write(to: url, atomically: true, encoding: .utf8)
    }
}
