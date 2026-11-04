# 实体 — u6-migration

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)、[故事 stories](../../../inception/user-stories/stories.md)（US4.1/4.2）、[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR6.x、FR7.4、NFR4）、[组件目录 components](../../../inception/domain-design/components.md)、[ADR decisions](../../../inception/domain-design/decisions.md)（ADR-005 报告通道并入迁移器退役）。U6 kind=library；原始 md 永不写删（NEVER 规则）。

## source-of-truth

```yaml
entities:
  - name: MigrationRunner
    kind: orchestrator
    description: 迁移编排（检测→解析→建条目→挂状态→校验→报告），幂等可重试；**迁移完成判据持久化**（MigrationState，见 BR6.1）
    attributes:
      - {name: detect, type: "() -> MigrationNeed", constraints: "检测 MigrationState 未标记完成 且（旧 SwiftData 库存在或报告目录含 md）"}
      - {name: run, type: "() async -> MigrationReport"}
      - {name: retry, type: "() async -> MigrationReport", constraints: "幂等：已迁移条目经 canonicalKey 判重跳过（FR6.2）"}
  - name: MigrationState
    kind: persisted-flag
    description: 迁移完成标记（落新库旁的 UserDefaults 键 migration.completed.v1）——持久化判据，解决「md 永在则检测永真」的闭环问题（BR6.1）
    attributes: [{name: completed, type: Bool}, {name: completedAt, type: "Date?"}]
  - name: ItemDraftSource
    kind: port
    description: key 推导与 draft 构造的**唯一授权入口**——C1 增补请求：ItemStoring 暴露 `draft(url:) -> ItemDraft` 与 `draft(name:) -> ItemDraft`（canonicalKey 推导收在 U1，owner=u1，additive；防第二套 key 推导——AC4.1.4/ALWAYS 规则）
    attributes: [{name: draft, type: "(source: CaptureSource, value: String) -> ItemDraft"}]
  - name: MigrationNeed
    kind: value-object
    description: 检测结果（Q1=A 检测即迁的判定输入）
    attributes: [{name: hasLegacyStore, type: Bool}, {name: reportFileCount, type: Int}]
  - name: LegacyReportSource
    kind: adapter
    description: 旧报告 md 的退役封装——经既有 DailyReportParser 解析，产物转为 ItemDraft 序列；只读
    attributes: [{name: loadAll, type: "() throws -> [ItemDraft]"}]
  - name: LegacyStateSource
    kind: adapter
    description: 旧 SwiftData UserStateStore 读取（状态/收藏/笔记/已阅）；只读
    attributes: [{name: loadAll, type: "() throws -> [LegacyUserMark]"}]
  - name: LegacyUserMark
    kind: value-object
    description: 旧状态记录（canonicalKey 沿用 URLNormalizer 语义——key 兼容按 ALWAYS 规则评估）
    attributes: [{name: canonicalKey, type: String}, {name: status, type: "Status?"}, {name: isFavorite, type: Bool}, {name: note, type: "String?"}, {name: isRead, type: Bool}]
  - name: MigrationReport
    kind: value-object
    description: 迁移结果与校验证据（差异清单可重试入口）
    attributes:
      - {name: migratedCount, type: Int}
      - {name: marksApplied, type: Int}
      - {name: verification, type: "VerificationResult", constraints: "数量与状态分布 100% 比对（NFR4）"}
      - {name: discrepancies, type: "[Discrepancy]", constraints: "不一致逐条列出（AC4.1.2）"}
  - name: VerificationResult
    kind: value-object
    description: 迁移后校验：**BaselineCounts（归并后有效基线）** vs 新库实际；孤儿 mark 不计入失败（单列清单）
    attributes: [{name: passed, type: Bool, constraints: "孤儿>0 不置 false（见 BR6.3a）"}, {name: baseline, type: BaselineCounts}, {name: actual, type: "[String: Int]"}]
  - name: Discrepancy
    kind: value-object
    description: 差异清单条目（可重试定位）
    attributes: [{name: canonicalKey, type: "String?"}, {name: kind, type: "enum[countMismatch, statusMismatch, missingMark, orphanMark]"}, {name: detail, type: String, constraints: "人读说明：如涉及文件名/旧条数/新条数"}]
  - name: BaselineCounts
    kind: value-object
    description: 校验基线（BR6.4）——**归并后有效基线**：md 全量解析经 draft 构造后、按 C1 upsert 判重归并的**期望结果**（在写入前对 draft 序列本地归并预演得出），而非 md 原始条数；状态分布同理取旧 SwiftData 有效挂载集（孤儿剔除后）
    attributes: [{name: itemCount, type: Int}, {name: statusDistribution, type: "[String: Int]"}]
  - name: MigrationFirstRunCard
    kind: presentation
    description: 首启卡（组合根挂接、U4 呈现）：进度/结果/差异清单+重试（Q1=A 通过自动收起）
    attributes: [{name: state, type: "enum[detecting, running, passed, discrepancies]"}]
relationships:
  - {from: MigrationRunner, to: LegacyReportSource, cardinality: "1→1", via: "md 先行（Q2=A）"}
  - {from: MigrationRunner, to: LegacyStateSource, cardinality: "1→1"}
  - {from: MigrationRunner, to: LibraryItem, cardinality: "1→N", via: "C1 upsert（归并语义沿用）"}
  - {from: MigrationRunner, to: UserMark, cardinality: "1→N", via: "C1 mark（key 挂载）"}
  - {from: MigrationRunner, to: MigrationReport, cardinality: "1→1"}
```

## 实体集摘要

一编排器（MigrationRunner，幂等重试）+ 两只读源适配器（md 报告退役封装 / 旧 SwiftData 状态）+ 报告值对象族（校验/差异清单）。写入全经 C1 端口（upsert 归并 + mark 挂载）；原始 md 与旧库均只读。Presentation 侧仅首启卡状态（U4 呈现）。
