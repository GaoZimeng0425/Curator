import Foundation
import SwiftData

// MARK: - 旧状态值对象

/// 旧 ProjectState 的只读投影（functional-design 实体 LegacyUserMark）。
/// 为什么折成值对象：迁移报告与差异清单要长期留档，不能持有托管对象引用；
/// isRead 是 v0.1 triagedAt 的语义投影（点开即已阅离箱）。
struct LegacyUserMark: Equatable {
    let canonicalKey: String
    let status: ProjectStatus?
    let isFavorite: Bool
    let note: String?
    let isRead: Bool
}

// MARK: - 注入协议位

/// 旧状态源注入位：MigrationRunner 依赖此协议而非具体读取器——
/// 测试注入内存实现（合成旧状态零真数据），生产由 LegacyStoreReader 落地。
protocol LegacyStateSourcing {
    func loadAll() throws -> [LegacyUserMark]
}

// MARK: - 可失败只读读取器（nfr-req R-01 / nfr-design R-02）

/// 旧 SwiftData 状态库的可失败只读封装。
///
/// nfr-design R-02：本类型即 functional-design 实体 **LegacyStateSource 的落地实现**
/// （双名并一）——打开失败（init 返回 nil）与逐条读取失败（loadAll 抛错）
/// 均由调用方映射错误矩阵「旧 SwiftData 读失败」清单行（kind=countMismatch + detail 注明）。
///
/// nfr-req R-01：**绝不沿用 UserStateStore 的 fatalError init**——迁移路径里旧库
/// 打不开是可呈报可重试的故障，不是启动期死穴；沿 fatalError 会让损坏旧库
/// 变成每次启动的崩溃循环。
@MainActor
final class LegacyStoreReader {
    private let context: ModelContext

    init?(url: URL) {
        // 只读打开：allowsSave 关死写路径——「旧库只读保留」由类型系统兜住，
        // 不靠调用方自觉（NFR4.2）。schema 与 v0.1 UserStateStore 完全一致（tech-stack T2）。
        guard
            let container = try? ModelContainer(
                for: ProjectState.self,
                configurations: ModelConfiguration(url: url, allowsSave: false)
            )
        else { return nil }
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    func loadAll() throws -> [LegacyUserMark] {
        let states = try context.fetch(FetchDescriptor<ProjectState>())
        // 为什么按 key 排序：清单与状态分布断言需要确定顺序，不受库内行序影响。
        return states
            .sorted { $0.key < $1.key }
            .map { state in
                LegacyUserMark(
                    canonicalKey: state.key,
                    status: state.status,
                    isFavorite: state.favorite,
                    note: state.note.isEmpty ? nil : state.note,
                    isRead: state.triagedAt != nil
                )
            }
    }

    /// v0.1 UserStateStore 默认 ModelContainer 的落点镜像（bundle id 目录下 default.store）。
    /// 为什么约定式镜像：UserStateStore 不暴露该路径且本单元不修改它——
    /// 迁移完成后此约定失效与否直接由 MigrationState 标记判定，路径只用于首启检测。
    static func defaultLegacyStoreURL() -> URL {
        URL.applicationSupportDirectory
            .appending(path: "dev.curator.Curator")
            .appending(path: "default.store")
    }
}

extension LegacyStoreReader: LegacyStateSourcing {}
