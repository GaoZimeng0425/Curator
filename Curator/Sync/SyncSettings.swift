import Foundation

// MARK: - GitHub 同步：设置与界面状态类型（规范 §4.5）

//
// 仓库 / 分支 / 开关 / 拉取间隔存在 UserDefaults；关联情形、阶段、状态行文案是纯数据。
// 调度与同步在 GitHubSyncCenter.swift。

nonisolated struct SyncSettings: Sendable, Equatable {
    var enabled: Bool
    /// `拥有者/仓库名`；空 = 未关联
    var repository: String
    var branch: String
    var pullIntervalMinutes: Int

    static let enabledKey = "sync.enabled"
    static let repositoryKey = "sync.repository"
    static let branchKey = "sync.branch"
    static let intervalKey = "sync.pullIntervalMinutes"
    static let intervalChoices = [15, 30, 60, 120]
    static let defaultInterval = 30

    static func load(from defaults: UserDefaults) -> SyncSettings {
        let minutes = defaults.integer(forKey: intervalKey)
        return SyncSettings(
            enabled: defaults.bool(forKey: enabledKey),
            repository: defaults.string(forKey: repositoryKey) ?? "",
            branch: defaults.string(forKey: branchKey) ?? "",
            pullIntervalMinutes: intervalChoices.contains(minutes) ? minutes : defaultInterval
        )
    }

    func save(to defaults: UserDefaults) {
        defaults.set(enabled, forKey: Self.enabledKey)
        defaults.set(repository, forKey: Self.repositoryKey)
        defaults.set(branch, forKey: Self.branchKey)
        defaults.set(pullIntervalMinutes, forKey: Self.intervalKey)
    }

    var isLinked: Bool {
        !repository.isEmpty && !branch.isEmpty
    }
}

nonisolated enum SyncLinkState: Sendable, Equatable {
    case unknown
    case checking
    /// 资料库目录就是这个仓库的工作副本
    case linked
    /// 目录还不是 git 仓库，或没关联远端；libraryIsEmpty 决定给「克隆」还是「关联 / 新建」
    case unlinked(libraryIsEmpty: Bool, suggestedRepository: String?)
    /// 是仓库也有关联，但和设置里对不上（换了目录、手工改过）
    case broken(reason: String)
}

nonisolated enum SyncTrigger: Sendable, Equatable {
    case launch, timer, writeSettled, manual, quit
}

nonisolated enum SyncPhase: Sendable, Equatable {
    case idle
    case syncing(SyncTrigger)
    case conflict([String])
}

/// 状态行文案（纯函数，单测直接测）
nonisolated enum GitHubSyncStatus {
    static func line(
        phase: SyncPhase,
        lastSyncDate: Date?,
        lastError: String?,
        pendingChanges: Int,
        timeText: String
    ) -> String {
        switch phase {
        case .syncing:
            return "同步中…"
        case let .conflict(files):
            return "有 \(files.count) 个文件冲突，需要手工处理"
        case .idle:
            break
        }
        if let lastError {
            return "失败：\(lastError)"
        }
        if pendingChanges > 0 {
            return "有 \(pendingChanges) 处改动待推送"
        }
        if lastSyncDate != nil {
            return "已同步 · \(timeText)"
        }
        return "还没同步过"
    }
}
