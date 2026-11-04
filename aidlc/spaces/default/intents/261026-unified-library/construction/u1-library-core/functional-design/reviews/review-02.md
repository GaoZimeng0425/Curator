## Review

**Date:** 2026-10-27T11:36:36Z
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict:** READY
**Verdict Dictated:** no

对抗式复核范围：entities.md / rules.md / functional-spec.md / traceability.json 对照阶段定义、Q&A（Q1=A 正文入索引）、单元定义 U1、story map 指派故事（US3.1/US3.2/US3.3 的六条 AC）、C1 契约、组件目录、团队实践与 project.md 硬约束。逐项验证了六条既往发现在工件中的实际落地（非口头声称），并专项排查修复引入的新缺陷：BR 重编号一致性（rules YAML ↔ 摘要表 ↔ functional-spec 派生视图 ↔ traceability 目标，全部一致且可解析）、更新语义与判重的交互、W1 步骤连贯性、traceability reverse 完备性（六条未被 coverage 命中的规则全部带解释，W4 已移出）。五条既往 Major/Minor 已修复；R-01 的更新语义主体已落地但其修复要求的 C1 端口承载与删除路径两点未落地，另有修复新引入的一处规则间矛盾。开放发现合计 0 Critical、2 Major、2 Minor，按判定规则为 READY——落地的五类模型、查询层与更新机制可实现，剩余两项均为局部补句级裁决而非结构性返工。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/functional-spec.md > 工作流 W1（条目写入）与 rules.md > BR1.1 | 写路径只设计了「创建/判重」：BR1.1 规定同 canonicalKey 命中时「不覆盖既有内容字段（仅 tags 并集）」，C1 端口 ItemStoring 也只有 find/upsert/snapshot，条目内容字段的更新与删除没有任何工作流承载——而组件目录给 ItemStore 的职责含「编辑/删除」。上游明确需要它：AC1.2.3 补抓补全标题（u2）、AC2.3.2 胶囊增删即时保存（u4，comboItems/purpose 是 LibraryItem 字段）、AC2.2.2 批量打标签（u5，tags 增可借并集、去无路径）；且「先裸链收录、后经扩展带正文重收同一 URL」会因判重命中直接丢弃 body。BR3.1 触发条件写了「更新时」重算 searchText，但更新路径本身未设计 | 增补条目更新（与删除）工作流：定义内容字段更新如何进入 ItemStore 及 C1 端口的对应演进（v1 内妥善加法）、更新/删除后 LibrarySnapshot 与 searchText 的重算，并明确判重命中时新信息（如 body、补抓元数据）的合并或丢弃策略 | Unresolved |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibrarySnapshot | 事实源 YAML 把 searchText 建模为整个快照上的单一 string（required: true），与 BR3.1（applies_to LibrarySnapshot.searchText 的逐条命中）、W1 第 5 步（「重算该条 searchText」）、C1 契约注释（snapshot 返回 [LibraryItem] 且「含派生 searchText」）的逐条目语义矛盾；同时描述中的「各自 UserMark」未建模为属性，而 W3/BR3.2/C1 LibraryQuerying 均要求 marks 作为查询输入。按该 YAML 直接建模会得到错误的数据形状 | 将 searchText 改为逐条目形态（如按 canonicalKey 的映射，或快照条目携带派生字段），并把 marks 建为显式属性，与 rules/工作流/契约的逐条语义一致 | Resolved (reviewer) |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/traceability.json > reverse | BR1.2（canonicalKey 推导——唯一保护 ALWAYS key 兼容规则的规则）既不是任何 coverage 行的 target，也缺席 reverse，属未解释的规则孤儿；reverse 中还混入非规则条目 W4（reverse 数组仅用于解释规则孤儿） | 为 BR1.2 补 reverse 行（依据 FR7.4/ADR-004，机制经 u2/u6 消费路径行使），并将 W4 移出 reverse（其义务已在 W4 工作流与单元定义中记录） | Resolved (reviewer) |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibraryItem.entity_constraints | 「type=report 的条目只能由迁移器（u6）写入」引用了不存在的 type 枚举值（report 是 origin 的枚举值，type 仅五类） | 改写为 origin=report 的条目只能由迁移器写入 | Resolved (reviewer) |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibraryItem.url constraints | 「article/videoLink/product 必填其一（url 或 imageFileRef）」的「其一」读作二选一，与 BR1.3（三类 url 必填）及 imageFileRef「仅 designImage」约束冲突，开发者在两处事实源间需自行裁决 | 措辞对齐 BR1.3：article/videoLink/product 的 url 必填，imageFileRef 仅 designImage 使用 | Resolved (reviewer) |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/functional-spec.md > 派生视图：规则摘要 | 该节只留一个指向 rules.md 的链接，未携带派生的规则摘要视图（阶段要求本文件携带该可读性视图） | 内联最小规则摘要表（保留链接亦可） | Resolved (reviewer) |
| R-07 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/rules.md > BR1.4 logic（及 entities.md > LibraryItem.update_semantics） | BR1.4 与 update_semantics 把 url 列入可更新内容字段，同时 canonicalKey 不可变，而 BR1.2 规定有 URL 条目的 key = URL 规范化结果——url 一旦被更新请求覆盖，存量 canonicalKey 即与条目自身 URL 的推导结果脱钩（或 url 实际不可更新），两条事实源规则在合法输入（更新请求携带 url）上无裁决，实现者只能猜测身份语义，且该脱钩触碰 project.md ALWAYS 的 key 推导一致性义务 | 裁决 url 的可变更性并写明：要么将 url 移入不可变清单（身份随首收 URL 固定，新 URL 再收录即独立新条目，与边界注记一致），要么明示 url 更新不重推导 canonicalKey、条目身份保持首收 key，并在 BR1.2 记录该例外 | New |
| R-08 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/rules.md > BR1.1 logic | BR1.1 仍写「命中 THEN 返回 existing（不新建、不覆盖既有内容字段）」，与 BR1.4 及 W1 步骤 3 的「命中且携带新内容则走更新语义返回 updated」在同一 upsert 触发上字面冲突——源事实文本未随修复同步，单独读 rules.md 的开发者会实现成永不覆盖 | 将 BR1.1 命中分支改写为交由 BR1.4 判定（仅无新内容时返回 existing），与 W1 及两处摘要表口径一致 | New |
| R-09 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/functional-spec.md > W1 步骤 3-4 | BR1.3 类型必填校验只出现在未命中创建分支；更新分支显式覆盖 url/imageFileRef 等字段后，条目状态是否仍须满足必填矩阵（如补抓或编辑把必填字段显式置空）未声明，W1 步骤 5 的「校验不过」未指明覆盖更新路径 | 在 W1 或 BR1.4 声明 BR1.3 约束对更新后的条目状态同样适用（或明确豁免并给理由） | New |

> R-01 Reviewer note: 修复大半落地：BR1.4 更新语义（显式覆盖、tags 并集、标识不可变）、entities 的 update_semantics、W1 更新分支与更新后单条重算 searchText、判重命中时新信息的合并策略均已就位，且 BR 编号在各文件间一致。但原修复要求的两点未落地：其一，C1 端口承载未演进——契约 C1 的 ItemStoring.upsert 仍为 (LibraryItem) -> created/existing 且 errors 明写「同 key 返回 existing（不抛错）」，与本设计新增的 updated 结果及「显式传入才覆盖、未传入保留」的部分更新请求形状（全实体 upsert 无法表达「未传入」）无任何对应，四个工件均未声明 C1 需在 v1 内做何加法，而契约汇总约定各消费单元按 C1 以 mock 并行开发（u2 补抓 FR2.4、u4 胶囊编辑/批量标签），集成期必然返工；其二，条目删除仍无工作流/规则/端口承载，仅状态机一格「调用方删除（保留 UserMark）」

> R-02 Reviewer note: LibrarySnapshot 已改为 entries: list of (LibraryItem, searchText) 逐条目派生 + marks map<canonicalKey, UserMark>，与 BR3.1 的 applies_to、W1 步骤 6 的单条重算、W3 的查询输入及 C1 的 snapshot/LibraryQuerying 形状一致

> R-03 Reviewer note: reverse 现仅含 BR1.1/BR1.2/BR1.3/BR1.4/BR2.1/BR2.2 六条规则条目且各带一句解释，W4 已移出；coverage 未命中的规则全部有解释，BR1.5 与 BR3.x 作为 coverage 目标不进 reverse，无未解释孤儿

> R-04 Reviewer note: entity_constraints 已改为「origin=report 的条目只能由迁移器（u6）写入」，type 枚举仅五类，origin 枚举含 report，与 C1 一致

> R-05 Reviewer note: url 约束已对齐 BR1.3：article/videoLink/product 必填、designImage/techStack 可空，entity_constraints 同步，无「必填其一」歧义

> R-06 Reviewer note: functional-spec 已内联最小规则摘要表（BR1.1/BR1.4 至 BR3.1-3.3 全覆盖）并保留指向 rules.md 的源说明
