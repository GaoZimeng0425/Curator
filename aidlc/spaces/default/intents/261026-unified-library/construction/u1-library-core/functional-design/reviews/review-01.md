## Review

**Date:** 2026-10-27T11:24:19Z
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict:** NOT-READY
**Verdict Dictated:** no

对抗式核查范围：entities.md / rules.md / functional-spec.md / traceability.json 对照阶段定义、C1 契约、组件目录、单元定义（U1 薄切片）、stories AC3.x、团队实践与 project.md 硬约束。六条 upstream AC 齐全且 target BR 均存在；BR3.1 正确闭合 C1 开放问题（Q1=A 正文入索引）；W4 薄切片与调试收录入口符合 U1 定义与 Walking Skeleton 实践；BR1.2 保留 URLNormalizer 兼容评估义务。以下为未能推翻的缺陷。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/functional-spec.md > 工作流 W1（条目写入）与 rules.md > BR1.1 | 写路径只设计了「创建/判重」：BR1.1 规定同 canonicalKey 命中时「不覆盖既有内容字段（仅 tags 并集）」，C1 端口 ItemStoring 也只有 find/upsert/snapshot，条目内容字段的更新与删除没有任何工作流承载——而组件目录给 ItemStore 的职责含「编辑/删除」。上游明确需要它：AC1.2.3 补抓补全标题（u2）、AC2.3.2 胶囊增删即时保存（u4，comboItems/purpose 是 LibraryItem 字段）、AC2.2.2 批量打标签（u5，tags 增可借并集、去无路径）；且「先裸链收录、后经扩展带正文重收同一 URL」会因判重命中直接丢弃 body。BR3.1 触发条件写了「更新时」重算 searchText，但更新路径本身未设计 | 增补条目更新（与删除）工作流：定义内容字段更新如何进入 ItemStore 及 C1 端口的对应演进（v1 内妥善加法）、更新/删除后 LibrarySnapshot 与 searchText 的重算，并明确判重命中时新信息（如 body、补抓元数据）的合并或丢弃策略 | New |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibrarySnapshot | 事实源 YAML 把 searchText 建模为整个快照上的单一 string（required: true），与 BR3.1（applies_to LibrarySnapshot.searchText 的逐条命中）、W1 第 5 步（「重算该条 searchText」）、C1 契约注释（snapshot 返回 [LibraryItem] 且「含派生 searchText」）的逐条目语义矛盾；同时描述中的「各自 UserMark」未建模为属性，而 W3/BR3.2/C1 LibraryQuerying 均要求 marks 作为查询输入。按该 YAML 直接建模会得到错误的数据形状 | 将 searchText 改为逐条目形态（如按 canonicalKey 的映射，或快照条目携带派生字段），并把 marks 建为显式属性，与 rules/工作流/契约的逐条语义一致 | New |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/traceability.json > reverse | BR1.2（canonicalKey 推导——唯一保护 ALWAYS key 兼容规则的规则）既不是任何 coverage 行的 target，也缺席 reverse，属未解释的规则孤儿；reverse 中还混入非规则条目 W4（reverse 数组仅用于解释规则孤儿） | 为 BR1.2 补 reverse 行（依据 FR7.4/ADR-004，机制经 u2/u6 消费路径行使），并将 W4 移出 reverse（其义务已在 W4 工作流与单元定义中记录） | New |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibraryItem.entity_constraints | 「type=report 的条目只能由迁移器（u6）写入」引用了不存在的 type 枚举值（report 是 origin 的枚举值，type 仅五类） | 改写为 origin=report 的条目只能由迁移器写入 | New |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/entities.md > LibraryItem.url constraints | 「article/videoLink/product 必填其一（url 或 imageFileRef）」的「其一」读作二选一，与 BR1.3（三类 url 必填）及 imageFileRef「仅 designImage」约束冲突，开发者在两处事实源间需自行裁决 | 措辞对齐 BR1.3：article/videoLink/product 的 url 必填，imageFileRef 仅 designImage 使用 | New |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u1-library-core/functional-design/functional-spec.md > 派生视图：规则摘要 | 该节只留一个指向 rules.md 的链接，未携带派生的规则摘要视图（阶段要求本文件携带该可读性视图） | 内联最小规则摘要表（保留链接亦可） | New |

### Summary

主要架构缺口是写入路径不完整：判重式 upsert 明确不覆盖内容字段，而编辑/更新/删除（补抓补全、胶囊编辑、批量标签、正文合并）既无工作流也无 C1 操作承载，将在 u2/u4/u5 并行消费时迫使冻结契约返工；另有两处事实源自相矛盾（LibrarySnapshot 形状、traceability 孤儿 BR1.2）。修复均为局部设计补全，无需重构已定的五类模型与查询层。
