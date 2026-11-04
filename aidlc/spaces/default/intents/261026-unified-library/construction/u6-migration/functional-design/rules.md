# 业务规则 — u6-migration

> 输入：[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR6.1-6.3、FR7.4、NFR4）、[故事 stories](../../../inception/user-stories/stories.md)（AC4.1.1-4、AC4.2.1-2）、[ADR-005](../../../inception/domain-design/decisions.md)、[U1 规则](../../u1-library-core/functional-design/rules.md)（BR1.1/1.2 归并）。

## source-of-truth

```yaml
rules:
  - id: BR6.1
    statement: 检测即迁（Q1=A）+ 持久化完成判据
    category: policy
    applies_to: MigrationRunner.detect/run + MigrationState
    trigger: 首次启动新版本（组合根挂接）
    logic: IF MigrationState.completed == false AND（旧 SwiftData 库存在 OR 报告目录含 md）THEN 自动执行迁移；迁移校验 passed 后写 MigrationState.completed=true（卡自动收起，此后不再检测/重跑）；中断（未写标记）重启后自动续跑——闭环由标记而非数据存在性承载
    violation: 完成后重跑/重复弹卡，或中断后断链 = 违反 AC4.1.1
    source: AC4.1.1, Q1=A
  - id: BR6.1a
    statement: key 推导唯一授权入口（C1 增补）
    category: constraint
    applies_to: ItemDraftSource（C1 增补请求，owner=u1）
    trigger: 迁移构造任何 ItemDraft
    logic: draft 构造与 canonicalKey 推导**只经 C1 ItemStoring 暴露的 draft(url:)/draft(name:)**（additive 增补；推导逻辑收在 U1——与 BR1.2 同一实现）；U6 不得复制/重写归一化逻辑
    violation: U6 内出现第二套 key 推导 = 违反 AC4.1.4/ALWAYS 规则（用例：迁移条目 key 与 U1 既有推导一致性断言）
    source: AC4.1.4, ALWAYS 规则
  - id: BR6.2
    statement: md 先行建条目，归并语义不变（Q2=A）
    category: constraint
    applies_to: MigrationRunner.run
    trigger: 迁移执行
    logic: md 报告全量解析（DailyReportParser 退役封装，只读）→ ItemDraft 经 C1 upsert（BR1.1 判重归并、BR1.2 合成 key 完全沿用——同 URL 归并结果与迁移前一致）；旧库同 URL 归并条目在迁移后保持同归并
    violation: 迁移改变归并结果 = 违反 AC4.1.4（用例：旧库归并样本迁移前后比对）
    source: AC4.1.4, FR6.1
  - id: BR6.3
    statement: 旧状态按 key 挂载；孤儿 mark 保留不挂载、单列清单不阻断
    category: policy
    applies_to: MigrationRunner.run
    trigger: md 条目全部落库后
    logic: 旧 SwiftData LegacyUserMark 按 canonicalKey 逐一经 C1 mark 挂载（key 兼容：URLNormalizer 语义未变，ALWAYS 规则兼容评估在案）；同 key 冲突以旧状态为准；**孤儿 mark（无对应条目——v0.1 正常存在）不挂载、保留在旧库不动，单列差异清单 kind=orphanMark 供查看，不计入校验失败**（BR6.3a）
    violation: 状态丢失（非孤儿）或孤儿导致校验永败 = 违反 NFR4/AC4.1.2
    source: NFR4, AC4.1.2
  - id: BR6.3a
    statement: 孤儿 mark 不阻断通过
    category: policy
    applies_to: VerificationResult.passed
    trigger: 校验判定
    logic: passed 由 BaselineCounts（孤儿剔除后的有效基线）决定；孤儿仅入清单呈报（卡仍可自动收起，清单留档可查）——避免「带孤儿的库永远收不起卡」或「删状态保通过」两坏
    violation: 孤儿计入失败导致卡永卡 = 体验红灯
    source: NFR4, AC4.1.2
  - id: BR6.4
    statement: 校验与差异清单（归并后有效基线 100% 比对）
    category: validation
    applies_to: MigrationReport.verification
    trigger: 迁移写入完成
    logic: 基线 = **归并后期望**（draft 序列本地归并预演——与 C1 upsert 同语义——得出期望条数/状态分布，非 md 原始条数）；比对全等 → passed=true（首启卡自动收起并写 MigrationState）；任何不等 → 差异清单逐条（四类，detail 含文件名/条数说明）+ 重试按钮（AC4.1.2）
    violation: 校验用原始条数致归并库永败 = 违反 NFR4；校验跳过或差异未列 = 违反 AC4.1.2
    source: AC4.1.2, NFR4
  - id: BR6.5
    statement: 幂等重试
    category: constraint
    applies_to: MigrationRunner.retry
    trigger: 用户点重试或迁移中断后重启
    logic: 重跑迁移时已存在条目经 C1 upsert 判重跳过重建（归并语义保证结果确定）；状态重挂幂等（同值写入无副作用）；原始 md 与旧库在任意阶段只读
    violation: 重试产生重复条目 = 违反 FR6.2
    source: FR6.2
  - id: BR6.6
    statement: 原始 md 永不写删
    category: constraint
    applies_to: LegacyReportSource
    trigger: 迁移任何阶段
    logic: md 文件只读打开（NEVER 规则）；迁移不改不删任何报告文件
    violation: 字节被修改 = 违反 AC4.1.3/NEVER 规则（用例：迁移前后文件哈希比对）
    source: AC4.1.3, FR7.4, NEVER 规则
  - id: BR6.7
    statement: 报告通道退役（ADR-005）
    category: policy
    applies_to: 组合根/设置
    trigger: 迁移完成后（与迁移同 Bolt 落地）
    logic: 移除 DirectoryWatcher 挂载与「选择报告根目录」设置项及诊断；旧目录新增/修改 md 不触发任何重扫或条目变化；归档只读访问保留
    violation: 迁移后仍有监听/重扫 = 违反 AC4.2.1/4.2.2
    source: AC4.2.1, AC4.2.2, FR6.3, ADR-005
```

## 规则摘要

| ID | 一句话 | 违反后果 |
|---|---|---|
| BR6.1 | 检测即迁 + MigrationState 持久化完成判据（闭环由标记承载） | AC4.1.1 红灯 |
| BR6.1a | key 推导只经 C1 draft(url/name) 增补入口（唯一授权） | 第二套推导=红灯 |
| BR6.2 | md 先行建条目，归并语义完全沿用（AC4.1.4） | 归并改变=红灯 |
| BR6.3 | 旧状态按 key 挂载，冲突以旧状态为准；孤儿保留单列不挂载 | 状态丢失=红灯 |
| BR6.3a | 孤儿不计入失败（卡可收起，清单留档） | 卡永卡=体验红灯 |
| BR6.4 | 归并后有效基线 100% 比对+差异清单+重试 | 原始基线永败=红灯 |
| BR6.5 | 幂等重试（upsert 判重跳过） | 重复条目=红灯 |
| BR6.6 | 原始 md 只读（字节不变，哈希比对钉死） | NEVER 红灯 |
| BR6.7 | 报告通道退役（移除监听/设置项） | 残留监听=红灯 |

## C1 增补请求（开放项，owner=u1）

`ItemDraftSource`：请求 C1 ItemStoring 以 additive 方式暴露 `draft(url:) -> ItemDraft` / `draft(name:) -> ItemDraft`（canonicalKey 推导收在 U1，与 BR1.2 同一实现）。落地前 U6 以**注入协议位**设计（同 U4 挂起接缝模式）。
