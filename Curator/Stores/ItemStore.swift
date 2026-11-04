import Foundation
import Observation
import SwiftData

// MARK: - 写入结果与错误

/// W1 写路径的三态出口：调用方按 created/existing/updated 分流呈现。
enum UpsertResult {
    case created(LibraryItem)
    case existing(LibraryItem)
    case updated(LibraryItem)
}

/// 数据层错误：字段级校验（BR1.3）/目标缺失/容器失败——
/// 调用方保留输入自行呈现（FR7.3 同型），库里不落半成品。
enum LibraryCoreError: Error, Equatable {
    case missingRequiredField(field: String)
    case itemNotFound(canonicalKey: String)
    case storageFailure(String)
}

// MARK: - 存取

/// 统一资料库存取：LibraryItem 与 UserMark 共享一个容器（ADR-001），
/// 全部在内存字典里判重/挂载，SwiftData 只承担持久化——
/// 与 UserStateStore 同构，切换 inMemory 即零磁盘副作用（测试硬约束）。
@Observable
@MainActor
final class ItemStore {
    private let context: ModelContext
    private let logger: any ItemStoreLogging

    private(set) var itemsByKey: [String: LibraryItem] = [:]
    private(set) var marksByKey: [String: UserMark] = [:]

    init(inMemory: Bool = false, logger: any ItemStoreLogging = PulseItemLog()) {
        self.logger = logger
        let configuration = inMemory
            ? ModelConfiguration(isStoredInMemoryOnly: true)
            : ModelConfiguration(url: Self.diskStoreURL)
        do {
            // 为什么独立文件名：v0.1 的 ProjectState 容器也在默认位置，
            // 两个 schema 落同一个 store 文件会互相踩踏。
            let container = try ModelContainer(
                for: LibraryItem.self, UserMark.self, configurations: configuration
            )
            context = ModelContext(container)
        } catch {
            // 沿 v0.1 启动期报告模式：容器打不开直接暴露，绝不静默重建（functional-spec 边界）。
            fatalError("无法打开统一资料库:\(error)")
        }
        context.autosaveEnabled = false
        let fetchedItems = (try? context.fetch(FetchDescriptor<LibraryItem>())) ?? []
        itemsByKey = Dictionary(
            fetchedItems.map { ($0.canonicalKey, $0) }, uniquingKeysWith: { first, _ in first }
        )
        let fetchedMarks = (try? context.fetch(FetchDescriptor<UserMark>())) ?? []
        marksByKey = Dictionary(
            fetchedMarks.map { ($0.canonicalKey, $0) }, uniquingKeysWith: { first, _ in first }
        )
    }

    private static var diskStoreURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "CuratorLibrary.sqlite")
    }

    // MARK: 读

    func find(_ canonicalKey: String) -> LibraryItem? {
        itemsByKey[canonicalKey]
    }

    var items: [LibraryItem] {
        Array(itemsByKey.values)
    }

    var marks: [String: UserMark] {
        marksByKey
    }

    /// 查询层输入的内存投影（BR3.2：查询只读快照，store 不持查询结果）。
    func snapshot() -> LibrarySnapshot {
        LibrarySnapshot(entries: Array(itemsByKey.values), marks: marksByKey)
    }

    // MARK: 条目写入（W1）

    /// BR1.1 收录落库：未命中 → BR1.3 校验 → 创建；
    /// 命中 → 判重归并（不新建、不覆盖内容字段，tags 并集是唯一例外）。
    /// 为什么命中不覆盖：收录重放绝不能冲掉用户编辑，内容更新必须走显式的 update。
    func upsert(_ draft: ItemDraft) throws -> UpsertResult {
        let key = draft.canonicalKey
        if let existing = itemsByKey[key] {
            if existing.apply(ItemChange(appendTags: draft.tags)) {
                do {
                    try persist(operation: "upsert 判重归并")
                } catch {
                    context.rollback()
                    throw error
                }
            }
            return .existing(existing)
        }

        let missing = LibraryItemValidation.missingRequiredFields(draft)
        guard missing.isEmpty else {
            let error = LibraryCoreError.missingRequiredField(field: missing[0])
            logger.recordFailure("upsert 校验拒绝", error: error)
            throw error
        }

        let item = LibraryItem(draft: draft)
        context.insert(item)
        do {
            try persist(operation: "upsert 保存")
        } catch {
            context.rollback()
            throw error
        }
        itemsByKey[key] = item
        return .created(item)
    }

    /// BR1.4 显式更新：内容字段传入才覆盖、tags 并集、searchText 单条重算。
    /// 无实际变化返回 false（调用方可省呈现）；目标缺失是错误而非静默 no-op。
    @discardableResult
    func update(canonicalKey: String, applying change: ItemChange) throws -> Bool {
        guard let item = itemsByKey[canonicalKey] else {
            let error = LibraryCoreError.itemNotFound(canonicalKey: canonicalKey)
            logger.recordFailure("update 目标缺失", error: error)
            throw error
        }
        let changed = item.apply(change)
        if changed {
            do {
                try persist(operation: "update 保存")
            } catch {
                context.rollback()
                throw error
            }
        }
        return changed
    }

    // MARK: 状态写入（W2，契约 C1 UserMarking：不抛错，失败只留痕）

    /// 弱挂载：条目不存在也照样建 mark（BR2.1），同 key 条目再收录即自动带出状态。
    func mark(_ canonicalKey: String, _ change: UserMarkChange) {
        let mark = mutableMark(canonicalKey)
        switch change {
        case let .status(status):
            mark.status = status
        case let .favorite(favorite):
            mark.favorite = favorite
        case let .note(note):
            mark.note = note
        case .read:
            // BR2.2 幂等：已有值不重写，也省一次保存。
            guard mark.readAt == nil else { return }
            mark.readAt = .now
        }
        do {
            try persist(operation: "mark 保存")
        } catch {
            logger.recordFailure("mark(\(canonicalKey))", error: error)
        }
        marksByKey[canonicalKey] = mark
    }

    // MARK: 私有

    /// 变更即保存（沿 v0.1 UserStateStore 语义）；失败先留痕再上抛，绝不吞错。
    private func persist(operation: String) throws {
        do {
            try context.save()
        } catch {
            logger.recordFailure(operation, error: error)
            throw LibraryCoreError.storageFailure(String(describing: error))
        }
    }

    private func mutableMark(_ canonicalKey: String) -> UserMark {
        if let existing = marksByKey[canonicalKey] {
            return existing
        }
        let mark = UserMark(canonicalKey: canonicalKey)
        context.insert(mark)
        marksByKey[canonicalKey] = mark
        return mark
    }
}
