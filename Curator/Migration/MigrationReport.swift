import Foundation

// MARK: - 差异清单条目（BR6.4 / fd R-06）

/// 差异清单条目：canonicalKey 为空表示文件级/库级差异（无单条归属）。
struct Discrepancy: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        /// 条数不等 / 文件级损坏 / 旧库读取失败（错误矩阵统一落点）
        case countMismatch
        case statusMismatch
        case missingMark
        /// 孤儿 mark：不计入校验失败，仅留档呈报（BR6.3a）
        case orphanMark
    }

    let canonicalKey: String?
    let kind: Kind
    /// 人读说明：涉及文件名/旧条数/新条数（fd R-06）。
    let detail: String

    var id: String {
        "\(kind.rawValue)|\(canonicalKey ?? "-")|\(detail)"
    }

    /// 是否阻断 passed（BR6.3a：孤儿只留档不阻断）。
    var blocksPass: Bool {
        kind != .orphanMark
    }
}

// MARK: - 校验基线（BR6.4 / fd R-04）

/// 归并后有效基线：draft 序列按 C1 upsert 同语义本地归并预演得出的**期望**，
/// 而非 md 原始条数；状态分布取旧库有效挂载集（孤儿剔除后）。
/// 用原始条数做基线会让任何含归并的库校验永败（fd R-04 反例）。
struct BaselineCounts: Codable, Equatable {
    var itemCount: Int
    /// ProjectStatus.rawValue → 期望条数
    var statusDistribution: [String: Int]
}

// MARK: - 校验结果

/// 基线 vs 新库实际。actual 与 baseline 同构——数量与状态分布两维逐项全等
/// 才算 100% 比对（NFR4）；passed 不受孤儿影响（BR6.3a）。
struct VerificationResult: Codable, Equatable {
    var passed: Bool
    var baseline: BaselineCounts
    var actual: BaselineCounts
}

// MARK: - 迁移报告（fd R-10 / nfr-design R-01：JSON 落盘留档）

/// 迁移结果与校验证据：值对象、可整体 JSON 化——首启卡收起后差异/孤儿清单
/// 「留档可查」的唯一载体（fd R-10），随完成标记一起收尾。
struct MigrationReport: Codable, Equatable {
    var migratedCount: Int
    var marksApplied: Int
    var verification: VerificationResult
    var discrepancies: [Discrepancy]
    /// 「接受残余差异」的用户确认时刻——非 nil 即留档的出口证据（fd R-08）。
    var acceptedAt: Date?
}

// MARK: - 落盘（Application Support/MigrationReport.json）

/// 报告落盘：UTF-8 JSON、passed 或接受残余确认时写入、永久保留（nfr-design R-01）。
/// 为什么独立 enum 而不是塞进 MigrationState：标记在 UserDefaults、报告在本地文件——
/// 两类载体寿命不同（标记可随用户重置，报告是审计留档永不清理）。
enum MigrationReportStore {
    static let fileName = "MigrationReport.json"

    static func defaultFileURL() -> URL {
        URL.applicationSupportDirectory.appending(path: fileName)
    }

    /// 永久保留 = 覆写不删除：新报告完整覆盖旧报告，但文件本身永不主动清理。
    static func write(_ report: MigrationReport, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(report)
        try data.write(to: url, options: .atomic)
    }

    static func load(from url: URL) -> MigrationReport? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(MigrationReport.self, from: data)
    }
}
