import Foundation

// MARK: - 检测结果值对象

/// 检测结果（Q1=A 检测即迁的判定输入）：hasLegacyStore/reportFileCount
/// 呈报给首启卡（MigrationFirstRunCardState 独立文件——U4 契约面），
/// 不承载「是否迁移」的判定——判定由 MigrationState 闭环承载。
struct MigrationNeed: Equatable {
    let hasLegacyStore: Bool
    let reportFileCount: Int
}

// MARK: - 迁移编排器（W1 主流程）

/// 迁移编排：检测即迁（Q1=A）→ md 先行（Q2=A）→ C1 upsert 归并沿用 → 状态挂载 →
/// 基线校验 → 完成标记闭环。写入全经 C1 端口（NFR4.4）；幂等可重试（BR6.5）；
/// 任何阶段失败只进清单不写标记——重启自动续跑。
@MainActor
final class MigrationRunner {
    private let store: ItemStore
    private let legacyStoreURL: URL
    private let legacyStateSource: (any LegacyStateSourcing)?
    private let reportSource: LegacyReportSource
    private let state: MigrationState
    private let reportFileURL: URL
    private let logger: any ItemStoreLogging

    init(
        store: ItemStore,
        reportRootURL: URL,
        legacyStoreURL: URL,
        state: MigrationState = MigrationState(),
        draftSource: any ItemDraftSourcing = ItemDraftSource(),
        legacyStateSource: (any LegacyStateSourcing)? = nil,
        reportFileURL: URL = MigrationReportStore.defaultFileURL(),
        logger: any ItemStoreLogging = PulseItemLog()
    ) {
        self.store = store
        self.legacyStoreURL = legacyStoreURL
        self.state = state
        reportSource = LegacyReportSource(rootURL: reportRootURL, draftSource: draftSource)
        // 注入源（测试 inMemory 旧状态）优先；缺省按旧库文件可失败打开
        self.legacyStateSource = legacyStateSource
        self.reportFileURL = reportFileURL
        self.logger = logger
    }

    // MARK: 检测（BR6.1）

    /// nil = 无需迁移（已完成 或 无旧数据）。
    /// 闭环由标记承载：md 永在、旧库只读保留 → 存在性永远为真，
    /// 「不再迁」的唯一判据是 MigrationState.completed。
    func detect() -> MigrationNeed? {
        guard !state.completed else { return nil }
        let hasLegacyStore = legacyStateSource != nil
            || FileManager.default.fileExists(atPath: legacyStoreURL.path)
        let reportFileCount = LegacyReportSource.dailyFileCount(rootURL: reportSource.rootURL)
        if !hasLegacyStore, reportFileCount == 0 {
            return nil
        }
        return MigrationNeed(hasLegacyStore: hasLegacyStore, reportFileCount: reportFileCount)
    }

    // MARK: 执行（W1）

    /// 迁移主流程。各阶段失败语义（错误矩阵）：md 损坏跳过入清单、旧库失败映射清单行、
    /// C1 写入异常中断——全部不写标记，重启幂等续跑；差异不阻断画廊（卡呈清单）。
    func run() async -> MigrationReport {
        // 1) md 先行（Q2=A）：全量解析，损坏文件跳过入清单（NFR5）
        let load: LegacyReportLoad
        do {
            load = try reportSource.loadAll()
        } catch {
            return failureReport(detail: "报告目录读取失败，迁移未执行:\(String(describing: error))")
        }
        var discrepancies = load.skipped

        // 2) 条目写入：C1 upsert——判重归并语义完全沿用（BR6.2）、重跑天然判重（BR6.5）
        let migratedCount: Int
        switch migrateItems(load.drafts) {
        case let .done(count):
            migratedCount = count
        case let .interrupted(detail):
            return failureReport(detail: detail)
        }

        // 3) 状态挂载（BR6.3/6.3a）：孤儿不挂载、单列清单留档
        let stateOutcome = loadLegacyState()
        var legacyMarks: [LegacyUserMark] = []
        switch stateOutcome {
        case let .marks(marks):
            legacyMarks = marks
        case let .failed(row):
            discrepancies.append(row)
        }
        let mountedKeys = Set(store.items.map(\.canonicalKey))
        let mounted = mountLegacyMarks(legacyMarks, mountedKeys: mountedKeys)
        discrepancies += mounted.orphanRows

        // 4) 校验（fd R-08 口径）与报告收尾
        let effectiveMarks = legacyMarks.filter { mountedKeys.contains($0.canonicalKey) }
        let report = verifyAndReport(
            migratedCount: migratedCount,
            marksApplied: mounted.marksApplied,
            effectiveMarks: effectiveMarks,
            expectedItemCount: Self.preplayBaseline(drafts: load.drafts).itemCount,
            discrepancies: discrepancies
        )
        // passed → 写标记（卡自动收起，闭环落定）+ 报告留档（fd R-10）
        if report.verification.passed {
            state.markCompleted()
            persistReport(report)
        }
        return report
    }

    /// 幂等重试 = 重跑（BR6.5）：已迁条目经 C1 upsert 判重跳过重建，
    /// 状态重挂同值写入无副作用。
    func retry() async -> MigrationReport {
        await run()
    }

    /// fd R-08 收尾出口：用户显式确认接受残余差异 → 写完成标记，清单随报告落盘留档。
    /// 为什么要求传入报告：确认动作锚定「用户看过的那份清单」，留档与呈报必须同一份。
    @discardableResult
    func acceptResidualDiscrepancies(_ report: MigrationReport) -> MigrationReport {
        var accepted = report
        accepted.acceptedAt = .now
        state.markCompleted()
        persistReport(accepted)
        return accepted
    }

    // MARK: 私有——阶段实现

    private enum StepOutcome<Value> {
        case done(Value)
        case interrupted(String)
    }

    private enum LegacyStateOutcome {
        case marks([LegacyUserMark])
        case failed(Discrepancy)
    }

    /// 逐条 upsert；C1 写入异常 → 中断（错误矩阵）：留痕 + 不写标记，重启续跑。
    private func migrateItems(_ drafts: [ItemDraft]) -> StepOutcome<Int> {
        var created = 0
        for draft in drafts {
            do {
                if case .created = try store.upsert(draft) {
                    created += 1
                }
            } catch {
                logger.recordFailure("迁移 upsert(\(draft.canonicalKey))", error: error)
                return .interrupted(
                    "条目写入失败，迁移中断:\(draft.canonicalKey) \(String(describing: error))"
                )
            }
        }
        return .done(created)
    }

    /// 旧状态源可失败打开 + 逐条读取——失败均映射错误矩阵「旧 SwiftData 读失败」
    /// 清单行（kind=countMismatch + detail 注明，nfr-req R-01 / nfr-design R-02）。
    private func loadLegacyState() -> LegacyStateOutcome {
        guard let source = makeLegacyStateSource() else {
            return .failed(Discrepancy(
                canonicalKey: nil,
                kind: .countMismatch,
                detail: "旧库打开失败（状态挂载已跳过，可重试）:\(legacyStoreURL.lastPathComponent)"
            ))
        }
        do {
            return try .marks(source.loadAll())
        } catch {
            return .failed(Discrepancy(
                canonicalKey: nil,
                kind: .countMismatch,
                detail: "旧 SwiftData 状态读取失败（状态挂载已跳过，可重试）:\(String(describing: error))"
            ))
        }
    }

    private struct MountOutcome {
        let marksApplied: Int
        let orphanRows: [Discrepancy]
    }

    /// 状态挂载：同 key 冲突以旧状态为准（BR6.3）——迁移是旧库语义的搬运，
    /// 不与迁移期新状态折中；.read 幂等（C1 保证已有值不重写）。
    private func mountLegacyMarks(
        _ legacyMarks: [LegacyUserMark], mountedKeys: Set<String>
    ) -> MountOutcome {
        var applied = 0
        var orphanRows: [Discrepancy] = []
        for legacy in legacyMarks {
            guard mountedKeys.contains(legacy.canonicalKey) else {
                // 孤儿（BR6.3/6.3a）：不挂载、原位保留旧库、单列清单、不计入失败
                orphanRows.append(Discrepancy(
                    canonicalKey: legacy.canonicalKey,
                    kind: .orphanMark,
                    detail: "孤儿 mark 留档（md 无对应条目，原位保留不挂载）"
                ))
                continue
            }
            applyLegacyMark(legacy)
            applied += 1
        }
        return MountOutcome(marksApplied: applied, orphanRows: orphanRows)
    }

    private func applyLegacyMark(_ legacy: LegacyUserMark) {
        if let status = legacy.status {
            store.mark(legacy.canonicalKey, .status(status))
        }
        if legacy.isFavorite {
            store.mark(legacy.canonicalKey, .favorite(true))
        }
        if let note = legacy.note, !note.isEmpty {
            store.mark(legacy.canonicalKey, .note(note))
        }
        if legacy.isRead {
            store.mark(legacy.canonicalKey, .read)
        }
    }

    /// 校验与报告组装（fd R-08 口径）：actual 只取迁移自身产物——
    /// origin=report 条目 + 迁移挂载的 mark；差异期用户的新收录/新状态不进比对，
    /// 否则清单停驻期的一次随手收录就会让重试永 false、卡永卡（fd R-08 反例）。
    private func verifyAndReport(
        migratedCount: Int,
        marksApplied: Int,
        effectiveMarks: [LegacyUserMark],
        expectedItemCount: Int,
        discrepancies: [Discrepancy]
    ) -> MigrationReport {
        var rows = discrepancies
        let reportItemCount = store.items.filter { $0.origin == .report }.count
        if reportItemCount != expectedItemCount {
            rows.append(Discrepancy(
                canonicalKey: nil,
                kind: .countMismatch,
                detail: "条数不等：基线 \(expectedItemCount) 条 / 新库 \(reportItemCount) 条"
            ))
        }
        var actualDistribution: [String: Int] = [:]
        for legacy in effectiveMarks {
            let mounted = store.marks[legacy.canonicalKey]
            if mounted == nil {
                rows.append(Discrepancy(
                    canonicalKey: legacy.canonicalKey,
                    kind: .missingMark,
                    detail: "状态挂载缺失:\(legacy.canonicalKey)"
                ))
                continue
            }
            if let actual = mounted?.status {
                actualDistribution[actual.rawValue, default: 0] += 1
            }
            if legacy.status != mounted?.status {
                rows.append(Discrepancy(
                    canonicalKey: legacy.canonicalKey,
                    kind: .statusMismatch,
                    detail: "状态不符：期望 \(legacy.status?.rawValue ?? "未定") / 实际 \(mounted?.status?.rawValue ?? "未定")"
                ))
            }
        }
        return MigrationReport(
            migratedCount: migratedCount,
            marksApplied: marksApplied,
            verification: VerificationResult(
                passed: rows.allSatisfy { !$0.blocksPass },
                baseline: BaselineCounts(
                    itemCount: expectedItemCount,
                    statusDistribution: Self.statusDistribution(of: effectiveMarks)
                ),
                actual: BaselineCounts(
                    itemCount: reportItemCount, statusDistribution: actualDistribution
                )
            ),
            discrepancies: rows,
            acceptedAt: nil
        )
    }

    // MARK: 私有——工具

    private func makeLegacyStateSource() -> (any LegacyStateSourcing)? {
        if let legacyStateSource {
            return legacyStateSource
        }
        return LegacyStoreReader(url: legacyStoreURL)
    }

    /// 归并预演：draft 序列按 canonicalKey 去重——与 C1 upsert 判重同语义
    /// （首现建条、后续判重跳过），得出期望条数；状态分布在挂载后按有效集补齐。
    private static func preplayBaseline(drafts: [ItemDraft]) -> BaselineCounts {
        var keys: Set<String> = []
        for draft in drafts {
            keys.insert(draft.canonicalKey)
        }
        return BaselineCounts(itemCount: keys.count, statusDistribution: [:])
    }

    private static func statusDistribution(of marks: [LegacyUserMark]) -> [String: Int] {
        var result: [String: Int] = [:]
        for mark in marks where mark.status != nil {
            result[mark.status!.rawValue, default: 0] += 1
        }
        return result
    }

    private func failureReport(detail: String) -> MigrationReport {
        let discrepancy = Discrepancy(
            canonicalKey: nil, kind: .countMismatch, detail: detail
        )
        let zero = BaselineCounts(itemCount: 0, statusDistribution: [:])
        return MigrationReport(
            migratedCount: 0,
            marksApplied: 0,
            verification: VerificationResult(passed: false, baseline: zero, actual: zero),
            discrepancies: [discrepancy],
            acceptedAt: nil
        )
    }

    /// 报告落盘失败只留痕不阻断：闭环判据是标记，留档是呈报义务（尽力而为 + 日志可查）。
    private func persistReport(_ report: MigrationReport) {
        do {
            try MigrationReportStore.write(report, to: reportFileURL)
        } catch {
            logger.recordFailure("迁移报告落盘", error: error)
        }
    }
}
