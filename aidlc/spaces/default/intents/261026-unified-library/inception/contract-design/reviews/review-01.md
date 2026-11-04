## Review

**Date:** 2026-10-27T08:41:10Z
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict:** READY
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/inception/contract-design/contract-summary.md > C4 spec > paths./capture.post.requestBody.fields.payload 与 C2 spec > schema.CapturePayload | C4 的 payload 字段清单含 body(正文)/title/favicon，但承接到主应用侧的唯一通道是 C2 的 CaptureSubmitting.submit(CapturePayload)，而 C2 的 CapturePayload 只有 source/value/imageBytes/suggestedType/note/tags/comboItems/purpose，没有 body/title/favicon 字段；CapturePayloadJSON 自身也未在契约中定义。文章正文按需求假设只在扩展路径获取（FR3.2/FR1.5），LibraryItem.body 依赖这条链路，按现契约扩展抓到的正文无法过 C2 边界落到条目上；favicon 在 LibraryItem 中更没有任何落点字段 | 在 C2 的 CapturePayload 中补上可选的 title/body（favicon 或补落点字段、或从 C4 payload 中移除并说明仅用于扩展 popup 自身展示），并给出 CapturePayloadJSON 到 CapturePayload 的字段映射；使两份契约的载荷形状一致 | New |
| R-02 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/contract-design/contract-summary.md > 契约总表 | 依赖 DAG 的 u5→u4 边（v5 设计语言与分区骨架复用）没有任何契约行承接，也没有一行说明该边为何不需要正式契约；文档头部声明「DAG 每条边一个候选契约」，其余六条边（u2→u1、u3→u2、u4→u1、u5→u1、u6→u1、u7→u3）均已覆盖，唯独这条被静默略过 | 为 u5→u4 补一行契约（例如卡片/浮层骨架的共享形状）或明示该边为同 target 内 UI 复用、无数据跨边界、不立正式契约的处置说明 | New |
| R-03 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/contract-design/contract-summary.md > C1 spec > schema.protocols 与 errors | C1 引用了 UserMark、UserMarkChange、Query、UpsertResult、LibraryError 等类型但均未给出形状：状态四态枚举、Query 的筛选/排序字段集都不在契约内。C1 声明 v1 内禁止 breaking 且消费单元按 Q1=A 用 inMemory mock 并行开发，u4/u6 在这些形状缺席时只能回看 v0.1 代码猜接口 | 在 C1 中补出 UserMark/UserMarkChange（含状态四态枚举）与 Query 的字段形状，或显式指回钉死这些形状的既有工件章节 | New |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/contract-design/contract-summary.md > C4 spec > timeouts | 客户端超时 2s 小于服务端处理预算 ≤5s：服务端可能在 popup 已判失败后仍完成收录，客户端失败态与实际结果不一致的情形契约未交代（重试因 FR2.5 判重天然安全，但这一点没有写下来） | 在 C4 补一句客户端超时后晚到成功的语义（例如重试幂等、命中 existing 即视为成功）或使两个时间预算对齐 | New |

### Summary

契约总表覆盖了全部七条 DAG 边中的六条加本地 HTTP 外部面，C1 实体形状与组件目录一致（含 purpose 字段落地领域评审 R-01），端口注入按 Q1=A 钉死并化解了单元生成评审 R-01 的接缝问题，错误/超时语义与 FR2.4/FR2.5/FR7.x 及 M5 交互规格对得上。主要缺口是 C4 与 C2 的载荷形状不闭合——扩展抓的文章正文按现契约无法跨过 C2 边界，建议在批准前补齐这一处映射。
