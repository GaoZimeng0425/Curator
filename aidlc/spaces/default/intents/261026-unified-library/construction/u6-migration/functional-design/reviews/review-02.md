## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-29T04:29:39Z
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.1（连同 entities.md 的 MigrationNeed） | BR6.1 的触发写「首次启动新版本」，但整个设计没有任何机制判定「首次/未完成迁移」：MigrationNeed 只看旧库与 md 是否存在，而迁移成功后这两个条件永远为真（md 永不删除、旧库只读且处置未写），MigrationReport 是纯值对象、无持久化完成标记。两种实现都出错——按存在性判定则每次启动重跑迁移、首启卡每次启动重现；按字面只跑一次则中断后重启不再续跑，与 W1「重启后重跑」直接矛盾。需求开放问题 4（迁移后旧 ProjectState 数据的承载方式，明确留待设计阶段决定）在本设计中也未落地。 | 增加持久化的迁移完成标记（如 MigrationReport 落库或偏好键，校验通过时置位），把触发条件改为「标记未置位且存在旧数据」，并写明迁移后旧库的处置方式（原位只读保留或归档）。 | Resolved (reviewer) |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/entities.md > LegacyReportSource.loadAll（连同 rules.md BR6.2） | ItemDraft 在实体模型与 W1 步骤 2 中被引用但全无定义（属性是什么、是否携带 canonicalKey 均未写）。同时 C1 契约只提供 find/upsert/snapshot/mark 动词，upsert 的入参 LibraryItem 已含 canonicalKey，即 key 由调用方推导，而 C1 没有暴露任何 key 推导入口。BR6.2 只断言「BR1.2 合成 key 完全沿用」，没有说明 U6 从哪里取得这一推导——实现者最省事的做法就是在迁移器里复制一份归一化逻辑，恰好制造出第二套 key 推导，正是 AC4.1.4 与 ALWAYS key 规则要防的事。 | 定义 ItemDraft 的形状，并钉死唯一推导来源：要么在 C1 共享 schema 中暴露 URLNormalizer 的 key 推导纯函数，要么明确由 U1 提供推导入口供迁移器调用，使 U6 自身不写任何 key 归一化代码。 | Resolved (reviewer) |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.3（与 BR6.4、functional-spec.md W2 联动） | 孤儿 mark 的处理两种读法都有坏结果：若「照常挂载 + 入差异清单」，则一次完全成功的迁移（数量与状态分布全等）也会带非空清单，此时 BR6.4 的 passed=true 与「清单非空」并存，首启卡该进 passed（自动收起）还是 discrepancies（展开清单）无定义；若「不挂载只入清单」，则与 C1 mark 仅按 canonicalKey 写入、无需条目存在的能力矛盾，也违背 U1「条目消失状态保留」语义。而孤儿 mark 在 v0.1（报告文件轮转或删除后状态仍在）是完全正常的存在。照此实现，任何带孤儿 mark 的库要么首启卡永远收不起（重试也消不掉，W2 明言重试后仍差异则清单保持），要么丢状态。 | 明确孤儿 mark 一律按 key 挂载（与 C1 及条目消失状态保留语义一致），并将其从差异清单改为信息性附注（或定义 passed 与信息项并存时的卡片状态推导），保证「全部挂载成功且比对全等 → passed、卡自动收起」这条路径可达。 | Resolved (reviewer) |
| R-04 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.4（连同 entities.md VerificationResult） | 「旧条目数 vs 新库条目数」没有定义旧侧基线是 md 原始解析条数还是 v0.1 归并后的有效条目数。AC4.1.4 明确迁移必须保留归并（同 URL 跨报告归并取 keys.min()），若实现者取原始解析数为基线，任何含归并的库校验永远不等：countMismatch 永久存在、重试无效（W2 规定重试后仍差异则清单保持、不自动循环）→ NFR4 的「100% 比对通过」不可达，首启卡永久滞留差异态。countMismatch 这个差异类别的判定含义整个悬在这条未定的基线上。 | 把校验基线写死为「迁移前旧库有效（归并后）条目数与状态分布」，并写明该基线的取数口径（旧库呈现视图或按 BR1.1/1.2 归并重放），确保含归并样本可以通过校验。 | Resolved (reviewer) |
| R-05 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/traceability.json > coverage 中 AC4.3.4 行 | AC4.3.4（收件箱「邮件契约」用例随模式退役并记录清单）在故事映射中属 US4.3/U4，ADR-005 也把退役清单落在 US4.3 落实；本设计的 W3 只覆盖报告通道退役，覆盖不了这条 AC。该行却标 OK，且 target（W3 报告通道退役……与 U4 的测试退役清单互补）不含任何 BRx.y——既不符合 OK 行 target 必须指向 rules.md 中 BRx.y 的要求，也是对 U6 设计范围的虚假覆盖声明，可能让门禁误以为 AC4.3.4 已由本单元落实。 | 将该行改为 N/A 并注明 target 为「delivered by u4-gallery-ui（退役清单在 U4 落实）」，或从 upstream_ids 中移除、交由 U4 追溯。 | Resolved (reviewer) |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/entities.md > Discrepancy | 错误矩阵要求 md 解析失败的差异条目「kind=countMismatch 注明文件」，但 Discrepancy 只有 canonicalKey 与 kind 两个属性，承载不了文件名或路径，实现者必须自行补字段。 | 给 Discrepancy 增加可选的来源文件字段（或通用 detail 字段），使「注明文件」可落地。 | Resolved (reviewer) |
| R-07 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/functional-spec.md > W1 状态机 | 状态机图中 Interrupted 只有入边（Running --> Interrupted），「重启后回 Running」只写在边标签里、没有画出出边，按图实现即为死端状态。 | 补画 Interrupted 到 Running 的出边（重启后重跑），使图中无死端。 | Resolved (reviewer) |
| R-08 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.4（连同 functional-spec.md W1 步骤 4/W2 与 BR6.1 闭环） | 校验写的是全等比对（「BaselineCounts vs 新库实际」「比对全等 → passed」）且差异态明确「不阻断启动（画廊可用）」，但未限定比对口径：差异清单停留期间用户在画廊收录新条目（origin 非 report）或改动任一条目状态，都会让「新库实际」永久偏离 draft 序列预演出的基线——重试幂等重跑也消不掉，卡滞留差异态、completed 永不置位；同时存在迁移自身无法修复的差异源（如损坏 md，BR6.6 只读不可写，只有用户修文件一条路），而 W2 只有「清单保持，可再次重试」、Q1=A 只有通过自动收起，没有「接受残余差异」的收尾出口。这两条路都会使 completed 永不置位，BR6.1 的触发在每次启动重新满足 → 每次启动自动重跑迁移并反复弹卡，正是 BR6.3a 想避免的「卡永卡」从另一扇门回来。 | 限定比对口径为迁移自身的产物（如 actual 只取 origin=report 条目与迁移挂载的状态分布，或改为包含性校验：期望键全部存在、旧有效状态全部就位），并为不可修复差异定义收尾出口（如用户确认接受残余差异后写 MigrationState.completed 并保留清单可查）。 | New |
| R-09 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/entities.md > ItemDraftSource（连同 rules.md「C1 增补请求」） | draft 签名写成 `(source: CaptureSource, value: String) -> ItemDraft`：CaptureSource 在 C1/U6 实体中均无定义（最近同名物是 C2（u2 契约）CapturePayload.source 的内联枚举，而 U6 不是 C2 消费方），且与 BR6.1a 及增补请求的 draft(url:)/draft(name:) 两方法形不一致；增补请求只给了构造方法、未列 ItemDraft 承载的字段集（title/type/tags/capturedAt 等 md 侧字段如何进入 draft），u1 仅凭该请求无法落地增补。另外实体关系与派生 ER 图均未列 MigrationRunner → ItemDraftSource。 | 把实体签名与 BR6.1a 两方法形对齐（去掉无定义的 CaptureSource 引用），在「C1 增补请求」中列出 ItemDraft 承载的字段集，并在 relationships/ER 中补 ItemDraftSource 边。 | New |
| R-10 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.3a（连同 entities.md MigrationReport） | 「孤儿仅入清单呈报（卡仍可自动收起，清单留档可查）」无载体支撑：MigrationReport 是 value-object，MigrationState 只有 completed/completedAt，首启卡 passed 自动收起后孤儿清单（及差异清单）无处可读，「留档可查」落空。 | 写明清单落点：MigrationReport 随 MigrationState 一并落盘，或定义从只读保留的旧库按需重算孤儿清单的查看入口。 | New |

> R-01 Reviewer note: entities.md 新增 MigrationState（persisted-flag，UserDefaults 键 migration.completed.v1，completed/completedAt）；BR6.1 改为「IF MigrationState.completed == false AND（旧 SwiftData 库存在 OR 报告目录含 md）THEN 自动执行迁移；迁移校验 passed 后写 completed=true（卡自动收起，此后不再检测/重跑）；中断（未写标记）重启后自动续跑——闭环由标记而非数据存在性承载」；W1 三处终态与之呼应。旧库处置由 BR6.5「原始 md 与旧库在任意阶段只读」+ BR6.3「保留在旧库不动」钉为原位只读保留。闭环成立。

> R-02 Reviewer note: entities.md 新增 ItemDraftSource（kind=port，「key 推导与 draft 构造的唯一授权入口」）；BR6.1a 钉死「draft 构造与 canonicalKey 推导只经 C1 ItemStoring 暴露的 draft(url:)/draft(name:)（additive；推导逻辑收在 U1——与 BR1.2 同一实现）；U6 不得复制/重写归一化逻辑」，violation 附一致性断言用例；rules.md 尾部「C1 增补请求（开放项，owner=u1）」注明落地前以注入协议位设计（同 U4 挂起接缝模式）。第二套推导的口子已关闭。

> R-03 Reviewer note: BR6.3 改为「孤儿 mark（无对应条目——v0.1 正常存在）不挂载、保留在旧库不动，单列差异清单 kind=orphanMark 供查看，不计入校验失败」；新增 BR6.3a「passed 由 BaselineCounts（孤儿剔除后的有效基线）决定；孤儿仅入清单呈报（卡仍可自动收起，清单留档可查）」；VerificationResult.passed 加约束「孤儿>0 不置 false」。两种坏读法（卡永卡/删状态保通过）均已消除，passed 路径可达。

> R-04 Reviewer note: entities.md 新增 BaselineCounts：「归并后有效基线：md 全量解析经 draft 构造后、按 C1 upsert 判重归并的期望结果（在写入前对 draft 序列本地归并预演得出），而非 md 原始条数；状态分布同理取旧 SwiftData 有效挂载集（孤儿剔除后）」；BR6.4 与 W1 步骤 2/4 同口径。含归并样本可通过校验，countMismatch 判定含义落定。

> R-05 Reviewer note: traceability.json AC4.3.4 改 status=N/A，target 注明「邮件契约用例退役清单由 u4-gallery-ui 交付（US4.3 归 U4…）；U6 仅承接报告通道退役（BR6.7/W3）——ADR-005 双退役面分工」，与 unit-of-work（退役清单 U4 执行）和 ADR-005 的归属一致，不再虚假覆盖。

> R-06 Reviewer note: Discrepancy 增 `{detail, String}` 字段（constraints「人读说明：如涉及文件名/旧条数/新条数」）；BR6.4「detail 含文件名/条数说明」与错误矩阵「注明文件」可落地。

> R-07 Reviewer note: W1 状态机补「Interrupted --> Running: 重启自动续跑（幂等跳过已迁）」出边，图上无死端，与 BR6.1 中断续跑语义一致。

### Summary

上一轮 7 项发现全部核实修复：MigrationState 持久化闭环、C1 draft(url/name) 唯一推导入口（owner=u1 增补请求+注入位）、孤儿不挂载不阻断、归并后有效基线、AC4.3.4 改 N/A、detail 字段、Interrupted 出边——归并沿用/md 只读/通道退役主线稳定，实现者可据此动工。剩余一个 Major 是校验收敛性：全等比对无口径限定 + 差异态画廊可用 + 不可修复差异源，会让重试永不收敛、completed 永不置位进而每次启动重跑弹卡，需限定比对口径并补「接受残余差异」的收尾出口；另有两处 Minor（draft 签名引用无定义类型且增补请求缺字段集、孤儿清单「留档可查」无载体）。按判定规则（0 Critical、1 Major、2 Minor）READY。
