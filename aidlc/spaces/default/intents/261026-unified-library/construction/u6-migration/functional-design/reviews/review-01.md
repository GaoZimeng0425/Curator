## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-29T04:18:31Z
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.1（连同 entities.md 的 MigrationNeed） | BR6.1 的触发写「首次启动新版本」，但整个设计没有任何机制判定「首次/未完成迁移」：MigrationNeed 只看旧库与 md 是否存在，而迁移成功后这两个条件永远为真（md 永不删除、旧库只读且处置未写），MigrationReport 是纯值对象、无持久化完成标记。两种实现都出错——按存在性判定则每次启动重跑迁移、首启卡每次启动重现；按字面只跑一次则中断后重启不再续跑，与 W1「重启后重跑」直接矛盾。需求开放问题 4（迁移后旧 ProjectState 数据的承载方式，明确留待设计阶段决定）在本设计中也未落地。 | 增加持久化的迁移完成标记（如 MigrationReport 落库或偏好键，校验通过时置位），把触发条件改为「标记未置位且存在旧数据」，并写明迁移后旧库的处置方式（原位只读保留或归档）。 | New |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/entities.md > LegacyReportSource.loadAll（连同 rules.md BR6.2） | ItemDraft 在实体模型与 W1 步骤 2 中被引用但全无定义（属性是什么、是否携带 canonicalKey 均未写）。同时 C1 契约只提供 find/upsert/snapshot/mark 动词，upsert 的入参 LibraryItem 已含 canonicalKey，即 key 由调用方推导，而 C1 没有暴露任何 key 推导入口。BR6.2 只断言「BR1.2 合成 key 完全沿用」，没有说明 U6 从哪里取得这一推导——实现者最省事的做法就是在迁移器里复制一份归一化逻辑，恰好制造出第二套 key 推导，正是 AC4.1.4 与 ALWAYS key 规则要防的事。 | 定义 ItemDraft 的形状，并钉死唯一推导来源：要么在 C1 共享 schema 中暴露 URLNormalizer 的 key 推导纯函数，要么明确由 U1 提供推导入口供迁移器调用，使 U6 自身不写任何 key 归一化代码。 | New |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.3（与 BR6.4、functional-spec.md W2 联动） | 孤儿 mark 的处理两种读法都有坏结果：若「照常挂载 + 入差异清单」，则一次完全成功的迁移（数量与状态分布全等）也会带非空清单，此时 BR6.4 的 passed=true 与「清单非空」并存，首启卡该进 passed（自动收起）还是 discrepancies（展开清单）无定义；若「不挂载只入清单」，则与 C1 mark 仅按 canonicalKey 写入、无需条目存在的能力矛盾，也违背 U1「条目消失状态保留」语义。而孤儿 mark 在 v0.1（报告文件轮转或删除后状态仍在）是完全正常的存在。照此实现，任何带孤儿 mark 的库要么首启卡永远收不起（重试也消不掉，W2 明言重试后仍差异则清单保持），要么丢状态。 | 明确孤儿 mark 一律按 key 挂载（与 C1 及条目消失状态保留语义一致），并将其从差异清单改为信息性附注（或定义 passed 与信息项并存时的卡片状态推导），保证「全部挂载成功且比对全等 → passed、卡自动收起」这条路径可达。 | New |
| R-04 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/rules.md > BR6.4（连同 entities.md VerificationResult） | 「旧条目数 vs 新库条目数」没有定义旧侧基线是 md 原始解析条数还是 v0.1 归并后的有效条目数。AC4.1.4 明确迁移必须保留归并（同 URL 跨报告归并取 keys.min()），若实现者取原始解析数为基线，任何含归并的库校验永远不等：countMismatch 永久存在、重试无效（W2 规定重试后仍差异则清单保持、不自动循环）→ NFR4 的「100% 比对通过」不可达，首启卡永久滞留差异态。countMismatch 这个差异类别的判定含义整个悬在这条未定的基线上。 | 把校验基线写死为「迁移前旧库有效（归并后）条目数与状态分布」，并写明该基线的取数口径（旧库呈现视图或按 BR1.1/1.2 归并重放），确保含归并样本可以通过校验。 | New |
| R-05 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/traceability.json > coverage 中 AC4.3.4 行 | AC4.3.4（收件箱「邮件契约」用例随模式退役并记录清单）在故事映射中属 US4.3/U4，ADR-005 也把退役清单落在 US4.3 落实；本设计的 W3 只覆盖报告通道退役，覆盖不了这条 AC。该行却标 OK，且 target（W3 报告通道退役……与 U4 的测试退役清单互补）不含任何 BRx.y——既不符合 OK 行 target 必须指向 rules.md 中 BRx.y 的要求，也是对 U6 设计范围的虚假覆盖声明，可能让门禁误以为 AC4.3.4 已由本单元落实。 | 将该行改为 N/A 并注明 target 为「delivered by u4-gallery-ui（退役清单在 U4 落实）」，或从 upstream_ids 中移除、交由 U4 追溯。 | New |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/entities.md > Discrepancy | 错误矩阵要求 md 解析失败的差异条目「kind=countMismatch 注明文件」，但 Discrepancy 只有 canonicalKey 与 kind 两个属性，承载不了文件名或路径，实现者必须自行补字段。 | 给 Discrepancy 增加可选的来源文件字段（或通用 detail 字段），使「注明文件」可落地。 | New |
| R-07 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/functional-design/functional-spec.md > W1 状态机 | 状态机图中 Interrupted 只有入边（Running --> Interrupted），「重启后回 Running」只写在边标签里、没有画出出边，按图实现即为死端状态。 | 补画 Interrupted 到 Running 的出边（重启后重跑），使图中无死端。 | New |

### Summary

归并沿用、md 只读、通道退役这三条主线设计是稳的（BR6.x 编号、Q1=A/Q2=A 落地、错误矩阵四类齐全、派生视图与 YAML 一致），但迁移闭环的三个关键机制留白：无完成判据（首启判定永久为真或中断后断链）、key 推导无取得入口（ItemDraft 未定义，逼出第二套推导的风险）、校验/孤儿语义自相矛盾（含归并或孤儿 mark 的库可能永远过不了校验、卡收不起），外加 AC4.3.4 一行虚假 OK 覆盖；实现者会被迫各自猜测并大概率做错其中至少一处。
