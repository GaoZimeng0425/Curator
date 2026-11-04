import CryptoKit
@testable import Curator
import SwiftData
import XCTest

// MARK: - 合成旧库构造器（tech-stack T5：测试内合成，零真数据零磁盘副作用）

/// 迁移测试的全景样本源（ALWAYS 规则精神：md 临时目录随测随弃、旧状态 inMemory/临时 .store 合成）。
/// 覆盖：同 URL 跨文件归并、孤儿 mark、四状态分布矩阵、损坏 md、损坏旧库、空库。
@MainActor
enum LegacyFixtures {
    // 样本 URL 与推导后的规范 key（测试断言锚点——改 URL 必须同步改断言）
    static let mergeURL = "https://github.com/example/merge-sample"
    static let mergeURLVariant = "https://www.github.com/example/merge-sample/"
    static let mergeKey = "github.com/example/merge-sample"
    static let statusAURL = "https://github.com/example/status-a"
    static let statusAKey = "github.com/example/status-a"
    static let statusCURL = "https://github.com/example/status-c"
    static let statusCKey = "github.com/example/status-c"
    static let statusDURL = "https://github.com/example/status-d"
    static let statusDKey = "github.com/example/status-d"
    /// 只存在于旧状态库、md 里没有对应条目的孤儿 key（v0.1 正常形态，BR6.3a）。
    static let orphanKey = "github.com/example/orphan-mark-only"

    /// 合成旧状态条目（写入临时 .store 或注入内存源共用同一形状）。
    struct MarkSpec {
        var key: String
        var status: ProjectStatus?
        var favorite: Bool = false
        var note: String?
        var read: Bool = false
    }

    /// 四状态矩阵 + 收藏/笔记/已阅 + 孤儿：状态分布校验（BR6.4）的期望源。
    static var statusMatrixMarks: [MarkSpec] {
        [
            MarkSpec(key: statusAKey, status: .wantToTry),
            MarkSpec(key: mergeKey, status: .installed, favorite: true),
            MarkSpec(key: statusCKey, status: .inUse, note: "合成笔记", read: true),
            MarkSpec(key: statusDKey, status: .dropped),
            MarkSpec(key: orphanKey, status: .wantToTry),
        ]
    }

    // MARK: 临时目录

    static func makeTempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "curator-migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: md 报告根目录

    /// 单条日报样本（具名结构而非裸元组：字段承载 md 语义，改字段名即改样本契约）。
    struct ReportSample {
        let name: String
        let url: String
        let tagline: String
        let tags: String
    }

    /// 报告根目录：handbook/ 下两份日报（同 URL 跨文件 → 归并证据），可选损坏文件。
    /// 归并后期望条目数 = 4（mergeKey/aKey/cKey/dKey；merge 变体并入 mergeKey）。
    static func makeReportRoot(
        includeMergeSample: Bool = true,
        includeCorruptFile: Bool = false
    ) throws -> URL {
        let root = try makeTempDir()
        let handbook = root.appending(path: Source.macOS.handbookDirectoryName)
        try FileManager.default.createDirectory(at: handbook, withIntermediateDirectories: true)
        guard includeMergeSample else { return root }

        try reportMD(date: "2026-01-05", entries: [
            ReportSample(name: "合并甲", url: mergeURL, tagline: "首日收录", tags: "归并、样本"),
            ReportSample(name: "状态丙", url: statusCURL, tagline: "在用样本", tags: "矩阵"),
            ReportSample(name: "状态丁", url: statusDURL, tagline: "放弃样本", tags: "矩阵"),
        ]).write(
            to: handbook.appending(path: "2026-01-05.md"),
            atomically: true, encoding: .utf8
        )
        try reportMD(date: "2026-01-12", entries: [
            // 变体写法（www 前缀 + 尾斜杠）：URLNormalizer 归并语义的证据样本
            ReportSample(name: "合并甲", url: mergeURLVariant, tagline: "次日再现应归并", tags: "归并"),
            ReportSample(name: "状态甲", url: statusAURL, tagline: "想试样本", tags: "矩阵"),
        ]).write(
            to: handbook.appending(path: "2026-01-12.md"),
            atomically: true, encoding: .utf8
        )
        if includeCorruptFile {
            // 损坏 md：非法 UTF-8 字节——只读不可修复，迁移只能跳过入清单（NFR5）
            let corrupt: [UInt8] = [0xFF, 0xFE, 0x81, 0x23, 0x2A]
            try Data(corrupt).write(to: handbook.appending(path: "2026-01-13.md"))
        }
        return root
    }

    /// 与真实日报同构的最小 md 样本（详情段格式——与既有 fixture 契约一致）。
    private static func reportMD(date: String, entries: [ReportSample]) -> String {
        var lines = ["# macOS 开源应用日报 — \(date)", ""]
        for (index, entry) in entries.enumerated() {
            lines.append("## \(index + 1). [\(entry.name)](\(entry.url)) — \(entry.tagline)")
            lines.append("- **仓库**:\(entry.url)")
            lines.append("- **简介**:合成样本正文，供迁移测试使用。")
            lines.append("标签: \(entry.tags)")
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: 旧 SwiftData 状态库文件

    /// 用真实 ProjectState schema 在临时路径合成旧库（LegacyStoreReader 只读打开的对象）。
    static func makeLegacyStoreFile(marks: [MarkSpec]) throws -> URL {
        let url = try makeTempDir().appending(path: "legacy-\(UUID().uuidString).store")
        let container = try ModelContainer(
            for: ProjectState.self, configurations: ModelConfiguration(url: url)
        )
        let context = ModelContext(container)
        for mark in marks {
            let state = ProjectState(key: mark.key)
            state.status = mark.status
            state.favorite = mark.favorite
            if let note = mark.note {
                state.note = note
            }
            if mark.read {
                state.triagedAt = .now
            }
            context.insert(state)
        }
        try context.save()
        return url
    }

    /// 损坏旧库文件：非 SQLite 字节——可失败 init 的输入（nfr-req R-01：不崩溃）。
    static func makeCorruptStoreFile() throws -> URL {
        let url = try makeTempDir().appending(path: "corrupt-\(UUID().uuidString).store")
        try Data("这根本不是 SQLite 数据库".utf8).write(to: url)
        return url
    }

    /// 指向不存在路径的旧库 URL（「无旧库」场景）。
    static func absentStoreURL() throws -> URL {
        try makeTempDir().appending(path: "absent-\(UUID().uuidString).store")
    }

    // MARK: 隔离的 UserDefaults（MigrationState 测试专用）

    static func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "curator-migration-tests-\(UUID().uuidString)")!
    }
}

// MARK: - 数据层：MigrationState 闭环 + LegacyStoreReader 可失败打开（nfr-req R-01）

@MainActor
final class MigrationRunnerTests: XCTestCase {
    private func makeRunner(
        reportRoot: URL,
        legacyStoreURL: URL,
        state: MigrationState = MigrationState(defaults: LegacyFixtures.makeDefaults()),
        store: ItemStore = ItemStore(inMemory: true)
    ) -> MigrationRunner {
        MigrationRunner(
            store: store,
            reportRootURL: reportRoot,
            legacyStoreURL: legacyStoreURL,
            state: state
        )
    }

    /// BR6.1 闭环由标记承载：md 永在、旧库只读保留，存在性永远为真——
    /// 写入完成标记后 detect 必须不再触发（否则每次启动重跑+重复弹卡）。
    func testCompletedFlagSuppressesRedetection() throws {
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let runner = try makeRunner(
            reportRoot: LegacyFixtures.makeReportRoot(),
            legacyStoreURL: LegacyFixtures.absentStoreURL(),
            state: state
        )

        XCTAssertNotNil(runner.detect(), "未完成且报告目录含 md → 检测必须命中")
        state.markCompleted()
        XCTAssertNil(runner.detect(), "passed 写标记后 detect 不再触发")
        XCTAssertNotNil(state.completedAt, "置位时刻与标记成对落盘")
    }

    /// 无旧数据（标记未写、无旧库、无 md）→ 不检测不弹卡（W1 Idle 分支）。
    func testNoLegacyDataYieldsNoDetection() throws {
        let runner = try makeRunner(
            reportRoot: LegacyFixtures.makeReportRoot(includeMergeSample: false),
            legacyStoreURL: LegacyFixtures.absentStoreURL()
        )
        XCTAssertNil(runner.detect())
    }

    /// nfr-req R-01：损坏旧库文件 → 可失败打开映射清单行（kind=countMismatch），
    /// 绝不沿 UserStateStore 的 fatalError 路径崩溃；完成标记不写（重启幂等续跑）。
    func testCorruptLegacyStoreProducesDiscrepancyRowWithoutCrash() async throws {
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let runner = try makeRunner(
            reportRoot: LegacyFixtures.makeReportRoot(includeMergeSample: false),
            legacyStoreURL: LegacyFixtures.makeCorruptStoreFile(),
            state: state
        )

        let report = await runner.run()

        let rows = report.discrepancies.filter { $0.kind == .countMismatch }
        XCTAssertEqual(rows.count, 1, "损坏旧库映射为单条清单行")
        XCTAssertTrue(rows[0].detail.contains("旧库"), "清单行 detail 必须注明旧库来源")
        XCTAssertFalse(report.verification.passed)
        XCTAssertFalse(state.completed, "读失败不得写完成标记")
    }

    /// fd R-10 / nfr-design R-01：报告 JSON 落盘往返（UTF-8、覆盖写、可回读）——
    /// 「留档可查」的载体钉子。绿档整理期补充的特征化用例（纯值序列化）。
    func testMigrationReportPersistsRoundTrip() throws {
        let url = try LegacyFixtures.makeTempDir().appending(path: "MigrationReport.json")
        let report = MigrationReport(
            migratedCount: 4,
            marksApplied: 4,
            verification: VerificationResult(
                passed: false,
                baseline: BaselineCounts(itemCount: 4, statusDistribution: ["想试": 2]),
                actual: BaselineCounts(itemCount: 3, statusDistribution: ["想试": 1])
            ),
            discrepancies: [
                Discrepancy(canonicalKey: nil, kind: .countMismatch, detail: "条数不等：基线 4 条 / 新库 3 条"),
                Discrepancy(canonicalKey: LegacyFixtures.orphanKey, kind: .orphanMark, detail: "孤儿 mark 留档"),
            ],
            acceptedAt: Date(timeIntervalSince1970: 100)
        )

        try MigrationReportStore.write(report, to: url)

        let loaded = MigrationReportStore.load(from: url)
        XCTAssertEqual(loaded, report, "落盘往返必须逐字段等值")
        XCTAssertEqual(try String(data: Data(contentsOf: url), encoding: .utf8)?.isEmpty, false, "UTF-8 文本")
    }
}

// MARK: - 仓储层：两只读源适配器（LegacyReportSource / LegacyStoreReader=LegacyStateSource）

/// 读取中途恒失败的注入源（错误矩阵「旧 SwiftData 读失败」的失败注入）。
private struct ThrowingLegacyStateSource: LegacyStateSourcing {
    struct MidwayFailure: Error {}

    func loadAll() throws -> [LegacyUserMark] {
        throw MidwayFailure()
    }
}

extension MigrationRunnerTests {
    /// BR6.2/T1：md 全量解析经 DailyReportParser——逐条 entry 转 draft（origin=report、
    /// 文件名日期为 capturedAt、富文本进 body）。loadAll 不做归并——归并由 C1 upsert 承担。
    func testLegacyReportSourceParsesAllEntriesAsDrafts() throws {
        let root = try LegacyFixtures.makeReportRoot()
        let source = LegacyReportSource(rootURL: root, draftSource: ItemDraftSource())

        let load = try source.loadAll()

        XCTAssertEqual(load.drafts.count, 5, "两份日报 3+2 条 entry 全量转 draft（归并前）")
        XCTAssertEqual(load.skipped.count, 0)
        let urls = Set(load.drafts.map(\.url))
        XCTAssertEqual(
            urls,
            Set([
                LegacyFixtures.mergeURL, LegacyFixtures.mergeURLVariant,
                LegacyFixtures.statusAURL, LegacyFixtures.statusCURL, LegacyFixtures.statusDURL,
            ])
        )
        for draft in load.drafts {
            XCTAssertEqual(draft.origin, .report, "迁移条目 origin 一律 report")
            XCTAssertEqual(draft.type, .product)
            XCTAssertFalse(draft.title.isEmpty)
        }
        let mergeVariants = load.drafts.filter { $0.canonicalKey == LegacyFixtures.mergeKey }
        XCTAssertEqual(mergeVariants.count, 2, "同 URL 两写法在 draft 层仍是两条——归并发生在 upsert")
        let jan05 = load.drafts.first { $0.url == LegacyFixtures.statusCURL }
        XCTAssertEqual(
            jan05?.capturedAt,
            ProjectEntry.date(fromFileName: "2026-01-05.md"),
            "capturedAt 取文件名日期（确定性，幂等重跑可比）"
        )
    }

    /// NFR5：损坏 md（非法 UTF-8）跳过入清单（kind=countMismatch + 文件名 detail），
    /// 不阻断其余文件的迁移。旧 md 只读不可修复——用户修文件是唯一出路。
    func testCorruptMdFileIsSkippedIntoDiscrepancyDetail() throws {
        let root = try LegacyFixtures.makeReportRoot(includeCorruptFile: true)
        let source = LegacyReportSource(rootURL: root, draftSource: ItemDraftSource())

        let load = try source.loadAll()

        XCTAssertEqual(load.skipped.count, 1, "损坏文件单列一条差异行")
        XCTAssertEqual(load.skipped[0].kind, .countMismatch)
        XCTAssertTrue(
            load.skipped[0].detail.contains("2026-01-13.md"),
            "差异行 detail 必须注明损坏文件名（可定位可修复）"
        )
        XCTAssertEqual(load.drafts.count, 5, "其余文件照常解析，不因单文件损坏中断")
    }

    /// nfr-design R-02：LegacyStoreReader 即 LegacyStateSource 落地——
    /// 真实 ProjectState schema 临时库逐条读取：排序确定、isRead/note/favorite 语义投影完整。
    func testLegacyStoreReaderLoadsMarksFromSyntheticStore() throws {
        let url = try LegacyFixtures.makeLegacyStoreFile(marks: LegacyFixtures.statusMatrixMarks)
        let reader = try XCTUnwrap(LegacyStoreReader(url: url), "同 schema 临时旧库必须能只读打开")

        let marks = try reader.loadAll()

        XCTAssertEqual(marks.count, 5)
        XCTAssertEqual(marks.map(\.canonicalKey), marks.map(\.canonicalKey).sorted(), "排序确定")
        let inUse = try XCTUnwrap(marks.first { $0.canonicalKey == LegacyFixtures.statusCKey })
        XCTAssertEqual(inUse.status, .inUse)
        XCTAssertEqual(inUse.note, "合成笔记")
        XCTAssertTrue(inUse.isRead, "triagedAt 投影为 isRead")
        let merged = try XCTUnwrap(marks.first { $0.canonicalKey == LegacyFixtures.mergeKey })
        XCTAssertEqual(merged.status, .installed)
        XCTAssertTrue(merged.isFavorite)
    }

    /// 错误矩阵「旧 SwiftData 读失败」：逐条读取中途失败 → 映射清单行不崩溃，
    /// 条目迁移可先行完成（本步切片里 marksApplied 仍为 0，挂载随业务层落全）。
    func testLegacyStateMidwayFailureMapsToDiscrepancyRow() async throws {
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let runner = try MigrationRunner(
            store: ItemStore(inMemory: true),
            reportRootURL: LegacyFixtures.makeReportRoot(includeMergeSample: false),
            legacyStoreURL: LegacyFixtures.absentStoreURL(),
            state: state,
            legacyStateSource: ThrowingLegacyStateSource()
        )

        let report = await runner.run()

        let rows = report.discrepancies.filter { $0.kind == .countMismatch }
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows[0].detail.contains("旧 SwiftData"), "读取失败映射到「旧 SwiftData 读失败」清单行")
        XCTAssertFalse(state.completed, "读取失败不得写完成标记")
    }
}

// MARK: - 业务逻辑：MigrationRunner 编排全景（八项）

/// 内存旧状态源（测试注入的 inMemory 旧库——tech-stack T5）。
private struct InMemoryLegacyStateSource: LegacyStateSourcing {
    let marks: [LegacyUserMark]

    func loadAll() throws -> [LegacyUserMark] {
        marks
    }
}

extension MigrationRunnerTests {
    private func makeFullRunner(
        reportRoot: URL? = nil,
        marks: [LegacyUserMark],
        store: ItemStore = ItemStore(inMemory: true),
        state: MigrationState = MigrationState(defaults: LegacyFixtures.makeDefaults()),
        legacySource: (any LegacyStateSourcing)? = nil,
        reportFileURL: URL? = nil
    ) throws -> MigrationRunner {
        try MigrationRunner(
            store: store,
            reportRootURL: reportRoot ?? LegacyFixtures.makeReportRoot(),
            legacyStoreURL: LegacyFixtures.absentStoreURL(),
            state: state,
            legacyStateSource: legacySource ?? InMemoryLegacyStateSource(marks: marks),
            reportFileURL: reportFileURL
                ?? LegacyFixtures.makeTempDir().appending(path: "MigrationReport.json")
        )
    }

    private func legacyMarks(from specs: [LegacyFixtures.MarkSpec]) -> [LegacyUserMark] {
        specs.map {
            LegacyUserMark(
                canonicalKey: $0.key, status: $0.status,
                isFavorite: $0.favorite, note: $0.note, isRead: $0.read
            )
        }
    }

    /// 目录下全部日报的 SHA-256（AC4.1.3 哈希钉死的取样器）。
    private func mdFileHashes(_ root: URL) throws -> [String: String] {
        let handbook = root.appending(path: Source.macOS.handbookDirectoryName)
        let files = try FileManager.default.contentsOfDirectory(
            at: handbook, includingPropertiesForKeys: nil
        )
        var result: [String: String] = [:]
        for file in files {
            let data = try Data(contentsOf: file)
            result[file.lastPathComponent] = SHA256.hash(data: data).map {
                String(format: "%02x", $0)
            }.joined()
        }
        return result
    }

    /// AC4.1.4/BR6.2：同 URL 跨文件归并在迁移后保持——3+2 条 entry 归并 4 条，
    /// 首现内容为准、tags 并集（与迁移前 v0.1 归并结果一致，语义零改动）。
    func testMergeSampleMigratesWithUnchangedMergeSemantics() async throws {
        let store = ItemStore(inMemory: true)
        let runner = try makeFullRunner(marks: [], store: store)

        let report = await runner.run()

        XCTAssertEqual(report.migratedCount, 4)
        XCTAssertEqual(store.items.count, 4, "归并样本迁移前后条数一致")
        XCTAssertEqual(store.items.filter { $0.canonicalKey == LegacyFixtures.mergeKey }.count, 1, "同 URL 归并条目仍是一条")
        let merged = try XCTUnwrap(store.find(LegacyFixtures.mergeKey))
        XCTAssertEqual(merged.title, "合并甲", "首现内容为准（upsert 语义沿用）")
        XCTAssertEqual(Set(merged.tags), Set(["归并", "样本"]), "tags 并集只增不减")
        XCTAssertTrue(report.verification.passed)
        XCTAssertEqual(report.verification.baseline.itemCount, 4, "基线取归并后条数而非 md 原始条数（fd R-04）")
    }

    /// BR6.3/6.3a：孤儿 mark 不挂载、原位留档清单，不阻断 passed、不卡完成标记。
    func testOrphanMarksStayUnmountedWithoutBlockingPassed() async throws {
        let store = ItemStore(inMemory: true)
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let runner = try makeFullRunner(
            marks: legacyMarks(from: LegacyFixtures.statusMatrixMarks), store: store, state: state
        )

        let report = await runner.run()

        XCTAssertTrue(report.verification.passed, "孤儿不计入校验失败（BR6.3a）")
        let orphans = report.discrepancies.filter { $0.kind == .orphanMark }
        XCTAssertEqual(orphans.count, 1)
        XCTAssertEqual(orphans[0].canonicalKey, LegacyFixtures.orphanKey)
        XCTAssertNil(store.marks[LegacyFixtures.orphanKey], "孤儿不挂载进新库")
        XCTAssertEqual(report.marksApplied, 4, "四个有效 mark 全部挂载")
        XCTAssertTrue(state.completed, "带孤儿的库照样收卡")
        XCTAssertNil(runner.detect(), "passed 后闭环落定，不再检测")
    }

    /// BR6.4/NFR4：四状态矩阵 100% 比对通过；状态/收藏/笔记/已阅逐项挂载语义正确。
    func testStatusMatrixVerifiesHundredPercentAndMountsSemantics() async throws {
        let store = ItemStore(inMemory: true)
        let runner = try makeFullRunner(
            marks: legacyMarks(from: LegacyFixtures.statusMatrixMarks), store: store
        )

        let report = await runner.run()

        XCTAssertTrue(report.verification.passed)
        let expected: [String: Int] = ["想试": 1, "已装": 1, "在用": 1, "放弃": 1]
        XCTAssertEqual(report.verification.baseline.statusDistribution, expected, "基线=孤儿剔除后的有效挂载集")
        XCTAssertEqual(report.verification.actual.statusDistribution, expected, "实际分布与基线全等")
        XCTAssertEqual(store.marks[LegacyFixtures.statusAKey]?.status, .wantToTry)
        XCTAssertEqual(store.marks[LegacyFixtures.mergeKey]?.status, .installed)
        XCTAssertEqual(store.marks[LegacyFixtures.mergeKey]?.favorite, true)
        XCTAssertEqual(store.marks[LegacyFixtures.statusCKey]?.note, "合成笔记")
        XCTAssertNotNil(store.marks[LegacyFixtures.statusCKey]?.readAt, "isRead → readAt（幂等时刻）")
        XCTAssertEqual(store.marks[LegacyFixtures.statusDKey]?.status, .dropped)
    }

    /// AC4.1.3/BR6.6：迁移前后报告文件 SHA-256 逐字节不变。
    func testMigrationLeavesMdBytesUntouched() async throws {
        let root = try LegacyFixtures.makeReportRoot()
        let hashesBefore = try mdFileHashes(root)
        let runner = try makeFullRunner(reportRoot: root, marks: [])

        _ = await runner.run()

        XCTAssertEqual(try mdFileHashes(root), hashesBefore, "原始 md 一个字节都不能动")
    }

    /// BR6.5：幂等重跑无重复条目——已迁条目经 C1 upsert 判重跳过。
    func testIdempotentRerunCreatesNoDuplicates() async throws {
        let store = ItemStore(inMemory: true)
        let runner = try makeFullRunner(marks: [], store: store)

        let first = await runner.run()
        let second = await runner.retry()

        XCTAssertEqual(store.items.count, 4, "重跑不产生重复条目")
        XCTAssertEqual(first.migratedCount, 4)
        XCTAssertEqual(second.migratedCount, 0, "全部判重跳过")
        XCTAssertTrue(second.verification.passed)
    }

    /// BR6.1/W1：中断（未写标记）→ 重启自动续跑——条目先落、状态后补、终局闭环。
    func testInterruptedRunResumesAfterRestart() async throws {
        let store = ItemStore(inMemory: true)
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        // 第一次运行在状态挂载阶段失败 = 中断：条目已迁移、标记未写
        let interrupted = try makeFullRunner(
            marks: [], store: store, state: state, legacySource: ThrowingLegacyStateSource()
        )
        let interruptedReport = await interrupted.run()
        XCTAssertFalse(interruptedReport.verification.passed)
        XCTAssertFalse(state.completed)
        XCTAssertEqual(store.items.count, 4, "条目迁移先行完成（状态挂载失败不回滚条目）")

        // 重启：同一未写标记 → detect 命中 → 续跑补挂状态
        let resumed = try makeFullRunner(
            marks: legacyMarks(from: LegacyFixtures.statusMatrixMarks),
            store: store, state: state
        )
        XCTAssertNotNil(resumed.detect(), "中断后重启仍检测（闭环由标记承载）")
        let finalReport = await resumed.run()
        XCTAssertTrue(finalReport.verification.passed)
        XCTAssertTrue(state.completed)
        XCTAssertEqual(finalReport.migratedCount, 0, "已迁条目判重跳过")
        XCTAssertEqual(finalReport.marksApplied, 4)
    }

    /// fd R-08：比对口径限 origin=report（差异期新收录不污染校验）+
    /// 接受残余差异显式确认后写 completed、清单留档。
    func testVerificationScopesToReportOriginAndResidualAcceptanceArchives() async throws {
        // 差异期用户手动收录一条（origin=manual）
        let store = ItemStore(inMemory: true)
        _ = try store.upsert(ItemDraft(
            type: .article, title: "差异期新收录",
            url: "https://example.com/manual-add", origin: .manual
        ))
        let state = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let runner = try makeFullRunner(marks: [], store: store, state: state)
        let report = await runner.run()
        XCTAssertTrue(report.verification.passed, "manual 条目不计入比对口径")
        XCTAssertEqual(report.verification.actual.itemCount, 4)

        // 损坏 md = 迁移自身无法修复的差异源 → 清单停驻 + 显式确认出口
        let residualState = MigrationState(defaults: LegacyFixtures.makeDefaults())
        let residualFile = try LegacyFixtures.makeTempDir().appending(path: "MigrationReport.json")
        let residualRunner = try makeFullRunner(
            reportRoot: LegacyFixtures.makeReportRoot(includeCorruptFile: true),
            marks: [], state: residualState, reportFileURL: residualFile
        )
        let discrepant = await residualRunner.run()
        XCTAssertFalse(discrepant.verification.passed)
        XCTAssertFalse(residualState.completed, "差异停驻期不写标记")

        residualRunner.acceptResidualDiscrepancies(discrepant)
        XCTAssertTrue(residualState.completed, "显式确认后写 completed（收尾出口）")
        XCTAssertNil(residualRunner.detect())
        let archived = MigrationReportStore.load(from: residualFile)
        XCTAssertNotNil(archived?.acceptedAt, "确认时刻随清单落盘留档（fd R-08/R-10）")
        XCTAssertEqual(archived?.discrepancies, discrepant.discrepancies)
    }

    /// NFR5：损坏 md 跳过入 runner 报告清单（其余照常迁移、阻断 passed 待重试/确认）。
    func testCorruptMdSurfacesInRunnerReportWhileOthersMigrate() async throws {
        let runner = try makeFullRunner(
            reportRoot: LegacyFixtures.makeReportRoot(includeCorruptFile: true), marks: []
        )

        let report = await runner.run()

        XCTAssertFalse(report.verification.passed, "损坏文件的 countMismatch 阻断 passed（清单+重试）")
        XCTAssertTrue(report.discrepancies.contains { $0.detail.contains("2026-01-13.md") })
        XCTAssertEqual(report.migratedCount, 4, "损坏文件跳过，其余照常迁移")
    }
}

// MARK: - API/注入位：ItemDraftSource 一致性 + 零网络扫描（BR6.1a / infra R-01）

extension MigrationRunnerTests {
    /// BR6.1a 钉子（fd R-09 签名两方法形）：draft(url:)/draft(name:) 的 canonicalKey
    /// 必须与 U1 既有推导逐字一致——URL 变体全表对拍，防第二套 key 推导漂移。
    /// 守卫型用例：落地即绿即其目的（漂移即红）。
    func testItemDraftSourceKeysMatchU1Derivation() {
        let source = ItemDraftSource()
        let urlVariants = [
            "https://github.com/a/alpha/",
            "http://www.github.com/Beta/Beta.git",
            "https://GitHub.com/Case/Insens/",
            "https://example.com/x",
            LegacyFixtures.mergeURLVariant,
        ]
        for url in urlVariants {
            XCTAssertEqual(
                source.draft(url: url).canonicalKey,
                URLNormalizer.key(url),
                "URL 型 draft 的 key 必须就是 URLNormalizer 语义:\(url)"
            )
            XCTAssertEqual(
                source.draft(url: url).canonicalKey,
                ItemDraft(type: .product, title: "任意标题", url: url, origin: .report)
                    .canonicalKey,
                "迁移构造的 draft 与 U1 直构 draft 同 key（归并落点一致）:\(url)"
            )
        }
        XCTAssertEqual(
            source.draft(name: "合成技术栈").canonicalKey,
            ItemDraft(type: .techStack, title: "合成技术栈", origin: .report).canonicalKey,
            "名称型 draft 与 U1 合成 key 语义一致"
        )
        XCTAssertEqual(source.draft(url: "https://x.com/a").origin, .report)
    }

    /// infra R-01（NFR7.1 零网络）：迁移模块源码不得 import 网络框架、
    /// 不得出现 URLSession 等网络符号——迁移全程本地文件与本地库。
    /// 守卫型用例：读源码文件断言，漂移即红。
    func testMigrationModuleImportsNoNetworkFrameworks() throws {
        let migrationDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Curator/Migration")
        let files = try FileManager.default.contentsOfDirectory(
            at: migrationDir, includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "迁移模块源码目录必须可发现（路径漂移即红）")

        let forbiddenImports = ["Network", "CFNetwork"]
        let forbiddenSymbols = ["URLSession", "NSURLConnection", "NWConnection"]
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for framework in forbiddenImports {
                XCTAssertFalse(
                    source.contains("import \(framework)"),
                    "\(file.lastPathComponent) 不得 import 网络框架 \(framework)"
                )
            }
            for symbol in forbiddenSymbols {
                XCTAssertFalse(
                    source.contains(symbol),
                    "\(file.lastPathComponent) 不得出现网络符号 \(symbol)"
                )
            }
        }
    }
}

// MARK: - 退役执行：报告通道退役 + 首启挂接（BR6.7 / AC4.2.1 / AC4.2.2）

extension MigrationRunnerTests {
    /// 仓库根（测试文件上溯两级）。
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: repoRoot.appending(path: relativePath), encoding: .utf8)
    }

    /// AC4.2.1 行为面：退役后无任何 DirectoryWatcher 挂接——向旧报告目录写新 md，
    /// 等过原重扫防抖窗（600ms）之外，零重扫、零条目变化。
    func testRetiredChannelNeverRescansOnMdWrite() async throws {
        let root = try LegacyFixtures.makeReportRoot()
        // 让 LibraryStore 以临时根初始化：init 内赋值不触发 didSet——无扫描无监听，
        // 退役世界的真实起点（组合根已不再调用 scan/startWatching）。
        let defaults = UserDefaults.standard
        let originalRoot = defaults.string(forKey: "libraryRootPath")
        defaults.set(root.path, forKey: "libraryRootPath")
        defer {
            if let originalRoot {
                defaults.set(originalRoot, forKey: "libraryRootPath")
            } else {
                defaults.removeObject(forKey: "libraryRootPath")
            }
        }
        let library = LibraryStore()
        let itemStore = ItemStore(inMemory: true)
        let itemsBefore = itemStore.items.count

        let newReport = """
        # macOS 开源应用日报 — 2026-02-01

        ## 1. [新增样本](https://github.com/example/post-retirement) — 退役后写入

        - **仓库**:https://github.com/example/post-retirement
        - **简介**:不应触发任何重扫。

        标签: 退役
        """
        try newReport.write(
            to: root.appending(path: Source.macOS.handbookDirectoryName).appending(path: "2026-02-01.md"),
            atomically: true, encoding: .utf8
        )
        try await Task.sleep(for: .milliseconds(800))

        XCTAssertNil(library.lastScanAt, "退役后不发生任何扫描（AC4.2.1）")
        XCTAssertTrue(library.projects.isEmpty, "旧通道不再产生条目")
        XCTAssertEqual(itemStore.items.count, itemsBefore, "新库条目零变化")
    }

    /// AC4.2.2/W3 源码钉子（文件树时代契约升级）：组合根不再挂接扫描与监听、
    /// 首启迁移随文件树落地退役——导出已完成，启动不再触碰旧通道。
    /// 设置页只保留资料库目录选择器（wiki 根，命名 chooseWikiRoot）。
    /// 为什么源码级断言：单元测试束无法拉起第二个 App 实例做行为级验证——
    /// 组合根接线只能钉源码（与 infra R-01 零网络扫描同一承载模式）。
    func testCompositionRootRetiresReportChannelAndHooksMigration() throws {
        let app = try source("Curator/App/CuratorApp.swift")
        XCTAssertFalse(app.contains("startWatching"), "组合根不得再挂接 DirectoryWatcher（BR6.7）")
        XCTAssertFalse(app.contains("library.scan()"), "组合根不得再触发旧通道重扫")
        XCTAssertFalse(app.contains("重新扫描手册"), "旧通道诊断入口随退役移除")
        XCTAssertFalse(app.contains("MigrationRunner"), "迁移通道随文件树落地退役（P2 契约升级）")

        let settings = try source("Curator/Views/SettingsView.swift")
        XCTAssertFalse(settings.contains("手册根目录"), "设置页移除报告根目录段（AC4.2.2）")
        XCTAssertFalse(settings.contains("MigrationReportStore"), "迁移报告段随退役移除")
        XCTAssertFalse(settings.contains("chooseRoot"), "旧目录选择器命名不得复用（wiki 根为 chooseWikiRoot）")
    }

    /// 首启卡状态面推导（C-6/U4 契约）：passed 即收卡——孤儿清单在场也不影响（BR6.3a）。
    func testFirstRunCardStateDerivesFromReport() {
        func report(passed: Bool, orphans: Int) -> MigrationReport {
            MigrationReport(
                migratedCount: 4,
                marksApplied: 4,
                verification: VerificationResult(
                    passed: passed,
                    baseline: BaselineCounts(itemCount: 4, statusDistribution: [:]),
                    actual: BaselineCounts(itemCount: 4, statusDistribution: [:])
                ),
                discrepancies: (0 ..< orphans).map {
                    Discrepancy(canonicalKey: "orphan-\($0)", kind: .orphanMark, detail: "留档")
                },
                acceptedAt: nil
            )
        }
        XCTAssertEqual(MigrationFirstRunCardState.state(for: report(passed: true, orphans: 0)), .passed)
        XCTAssertEqual(
            MigrationFirstRunCardState.state(for: report(passed: true, orphans: 2)),
            .passed,
            "孤儿清单不阻断收卡（BR6.3a）"
        )
        XCTAssertEqual(
            MigrationFirstRunCardState.state(for: report(passed: false, orphans: 0)),
            .discrepancies
        )
    }
}
