# 功能规格 — u6-migration

> 输入：[实体 entities](entities.md)、[规则 rules](rules.md)、[ADR-005](../../../inception/domain-design/decisions.md)。工作流与状态机事实源；US4.1/US4.2。

## W1. 迁移主流程（US4.1）

```
首启（组合根）→ MigrationRunner.detect()
  MigrationState.completed==true → 不检测不弹卡（终）
  无旧数据（标记未写且无旧库无 md）→ 不显示首启卡（终）
  有旧数据 → 首启卡 state=running（进度）→ MigrationRunner.run():
    1. LegacyReportSource.loadAll()——md 全量解析（DailyReportParser 退役封装，只读，BR6.6）
    2. 逐条经 ItemDraftSource（C1 draft 增补/注入位，BR6.1a）→ C1 upsert（BR1.1/1.2 归并沿用，BR6.2）；
       同时对 draft 序列本地归并预演得出 BaselineCounts（BR6.4 基线）
    3. LegacyStateSource.loadAll() → 逐条 C1 mark 挂载（BR6.3；孤儿保留不挂载、单列清单）
    4. 校验：BaselineCounts（孤儿剔除）vs 新库实际（BR6.4/6.3a）
         全等 → MigrationReport(passed) → 写 MigrationState.completed=true → 首启卡自动收起（终）
         差异 → 首启卡 state=discrepancies（清单+重试按钮）；孤儿仅留档呈报不阻断通过
  迁移中断（进程退出，未写标记）→ 重启后自动重跑（BR6.5 幂等：upsert 判重跳过）
```

### W1 状态机

```mermaid
stateDiagram-v2
    [*] --> Detecting: 首启
    Detecting --> Idle: 已完成标记 或 无旧数据（不弹卡，终）
    Detecting --> Running: 有旧数据（自动）
    Running --> ParsingMd: 检测即迁
    ParsingMd --> UpsertingItems: md → draft（C1 增补入口）→ upsert（归并沿用）
    UpsertingItems --> MountingMarks: 条目就绪（基线预演完成）
    MountingMarks --> Verifying: 状态挂载完成（孤儿留档）
    Verifying --> Passed: 有效基线 100% 通过（写标记，卡自动收起，终）
    Verifying --> Discrepancies: 差异清单
    Discrepancies --> Running: 用户点重试（幂等）
    Running --> Interrupted: 进程退出（未写标记）
    Interrupted --> Running: 重启自动续跑（幂等跳过已迁）
```

## W2. 差异与重试（AC4.1.2 / FR6.2）

- 差异清单逐条呈现（Discrepancy 四类）；点重试 → 幂等重跑（已迁条目判重跳过）→ 重新校验。
- 重试后仍差异：清单保持，可再次重试（不自动循环）。

## W3. 报告通道退役（US4.2 / ADR-005）

- 迁移同 Bolt 落地：组合根移除 DirectoryWatcher 挂载；设置页移除「选择报告根目录」与相关诊断（归档只读除外）。
- 退役后旧目录新增/修改 md 零反应（AC4.2.1——用例：退役后写 md 断言条目数不变）。

## 错误与降级矩阵

| 失败点 | 行为 | 用户可见 |
|---|---|---|
| md 解析失败（单文件损坏） | 跳过该文件入差异清单（kind=countMismatch 注明文件），继续其余 | 清单行+重试 |
| 旧 SwiftData 读失败 | 条目迁移完成、状态挂载失败入清单 | 清单+重试 |
| C1 写入异常 | 中断上抛+记录器留痕；重启幂等续跑 | 首启卡保持 running/discrepancies |
| 校验差异 | 不阻断启动（画廊可用），卡显清单 | 差异清单+重试 |

## 派生视图

### 实体关系（派生自 entities.md）

```mermaid
erDiagram
    MigrationRunner ||--|| LegacyReportSource : "md 先行"
    MigrationRunner ||--|| LegacyStateSource : ""
    MigrationRunner ||--o{ LibraryItem : "C1 upsert"
    MigrationRunner ||--o{ UserMark : "C1 mark"
    MigrationRunner ||--|| MigrationReport : ""
    MigrationReport ||--|| VerificationResult : ""
    MigrationReport ||--o{ Discrepancy : ""
```

### 规则摘要（派生自 rules.md）

| 规则 | W 流程落点 |
|---|---|
| BR6.1 检测即迁 | W1 起步 |
| BR6.2 md 先行/归并不变 | W1 步骤 1-2 |
| BR6.3 状态挂载 | W1 步骤 3 |
| BR6.4 校验/清单 | W1 步骤 4 / W2 |
| BR6.5 幂等重试 | W2 |
| BR6.6 md 只读 | W1 步骤 1（全阶段） |
| BR6.7 通道退役 | W3 |
