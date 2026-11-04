import Foundation
import Observation
import SwiftData

/// 用户对单个项目的主观状态。挂在项目的规范 key 上,与 md 内容解耦:
/// md 重扫不触碰这里,项目消失后状态保留(再收录同一 URL 即复活)。
@Model
final class ProjectState {
    @Attribute(.unique) var key: String
    var statusRaw: String?
    var favorite: Bool = false
    var note: String = ""
    var triagedAt: Date?
    var statusChangedAt: Date?
    var modifiedAt: Date = Date.now

    init(key: String) {
        self.key = key
    }

    var status: ProjectStatus? {
        get { statusRaw.flatMap(ProjectStatus.init(rawValue:)) }
        set { statusRaw = newValue?.rawValue }
    }
}

@Observable
@MainActor
final class UserStateStore {
    private let context: ModelContext
    private(set) var states: [String: ProjectState]

    init(inMemory: Bool = false) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            let container = try ModelContainer(for: ProjectState.self, configurations: configuration)
            context = ModelContext(container)
            context.autosaveEnabled = false
            states = (try? context.fetch(FetchDescriptor<ProjectState>()))
                .map { fetched in
                    fetched.reduce(into: [String: ProjectState]()) { $0[$1.key] = $1 }
                } ?? [:]
        } catch {
            fatalError("无法打开用户状态库:\(error)")
        }
    }

    func state(_ key: String) -> ProjectState? {
        states[key]
    }

    func status(_ key: String) -> ProjectStatus? {
        states[key]?.status
    }

    func isFavorite(_ key: String) -> Bool {
        states[key]?.favorite ?? false
    }

    func isTriaged(_ key: String) -> Bool {
        states[key]?.triagedAt != nil
    }

    func setStatus(_ status: ProjectStatus, for key: String) {
        let s = mutable(key)
        s.status = status
        s.statusChangedAt = .now
        if s.triagedAt == nil {
            s.triagedAt = .now
        }
        commit(s, key)
    }

    func clearStatus(for key: String) {
        guard let s = states[key], s.status != nil else { return }
        s.status = nil
        commit(s, key)
    }

    func markTriaged(_ key: String) {
        let s = mutable(key)
        s.triagedAt = .now
        commit(s, key)
    }

    /// 标为未读:下次进入收件箱时重新出现(误点找回用,状态不受影响)。
    func markUnread(_ key: String) {
        guard let s = states[key] else { return }
        s.triagedAt = nil
        commit(s, key)
    }

    func toggleFavorite(_ key: String) {
        let s = mutable(key)
        s.favorite.toggle()
        if s.triagedAt == nil {
            s.triagedAt = .now
        }
        commit(s, key)
    }

    func setNote(_ note: String, for key: String) {
        let s = mutable(key)
        guard s.note != note else { return }
        s.note = note
        commit(s, key)
    }

    private func mutable(_ key: String) -> ProjectState {
        if let s = states[key] {
            return s
        }
        let s = ProjectState(key: key)
        context.insert(s)
        states[key] = s
        return s
    }

    private func commit(_ state: ProjectState, _ key: String) {
        state.modifiedAt = .now
        try? context.save()
        states[key] = state
    }
}
