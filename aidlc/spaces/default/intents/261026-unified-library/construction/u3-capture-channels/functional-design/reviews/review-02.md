## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-29T12:57:00Z
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | functional-spec.md > W4 / rules.md > BR3.7、BR3.6 / 契约接缝与增补落地 | C4 契约规定 multipart 的 payload JSON 文本字段为 source/value/suggestedType/note/tags/body(正文)/title/favicon，而 W4 第 3 步与 BR3.7 的桥接目标 C2 CapturePayload（契约 C2 schema 仅 source/value/imageBytes/suggestedType/note/tags/comboItems/purpose）没有 body/title/favicon 三个字段。设计未规定这三个字段在服务端的处置（丢弃/拒绝/保留透传），「C4 additive 增补请求」节也只提了 500 与 /health 鉴权，未提 C2 增补。后果：(a) u3 服务端实现者必须自行决定反序列化严格度与这三个字段的行为；(b) US5.2「正文随提交协议携带」到 C1 LibraryItem.body 的端到端路径在 C4→C2 边界断开（title/favicon 同理），且要等 u7 落地时才会暴露——届时 u3 已按猜测实现。 | 在 W4/BR3.6/BR3.7 写全 C4→C2 的逐字段映射，并显式声明非 C2 字段的处置；同时在「增补请求」节向 u2 提出 C2 additive 增补（body/title/favicon 透传进 CapturePayload），或明确声明 v1 丢弃这些字段并把该限制记录为 u7 的依赖前提。 | New |
| R-02 | Minor | entities.md > ImageStore / functional-spec.md > 契约接缝与增补落地 | 「ImageStore 同一实现 u2 ImageStoring + U4 ImageReading」的声明与两侧已交付代码形状不闭合：u4 ImageReading 要求 `resolve(_:) -> URL?`、`thumbnailFileURL(for:) -> URL?`，而 entities 声明 `resolve/thumbnailFileURL: (ImageFileRef) -> ImageResolution`（参数类型、标签、返回类型均不同）；u2 ImageStoring.store 返回 `String`，entities 返回 `ImageFileRef`。用重载并存、独立适配器还是修订 entities 形状未说明；ImageResolution（resolved/missing）↔ URL?（非 nil/nil）的映射也未写。组合根替换 PlaceholderImageReading 的意图明确，但实现者需自行猜出符合形状。 | 在 C3 增补落地节（或 entities）写明 ImageStore 满足两协议的确切方法形状与 ImageResolution↔URL? 的映射，或明确适配层的存在与归属。 | New |
| R-03 | Minor | entities.md > CaptureServer.start / functional-spec.md > W3 状态机 | `start: () -> ChannelDirectory` 与 W3 状态机不一致：starting 遇端口耗尽/启动异常进入 degraded（目录不写）是合法终态，但该签名无法表达「启动失败、无目录可返回」——失败时返回 nil、抛错还是返回带降级标记的结果未定义，实现者只能自行改造签名，违反「实体属性足以承载状态机」的一致性要求。 | 将 start 的结果形状改为可表达「通道关闭/降级」（如 `ChannelDirectory?` 或含 degraded 的结果类型），并与 W3 状态机、错误矩阵对齐。 | New |
| R-04 | Minor | traceability.json > coverage > AC5.1.1 | AC5.1.1 的 OK 行 target 为「W3 + W4（协议端…）」，未指向 rules.md 中任何 BRx.y；阶段规范要求每个 OK 行 target 命名一个或多个存在于 rules.md 的 BR ID（该行本可指向 BR3.4/BR3.5）。其余六行均合规，仅此行缺。 | 将 target 修订为如「W3 + W4 + BR3.4/BR3.5」。 | New |
| R-05 | Minor | rules.md > BR3.6 / functional-spec.md > W3、W4 / 错误与降级矩阵 | 「服务端单请求处理 ≤ 5s」仅作为预算陈述：达成机制（依赖 u2 各环节自身超时自然满足，还是服务端设强制 deadline 中断 submit）与超期后果（返回什么状态、是否留痕）均未定义，错误矩阵也没有对应行。规则按现状不可直测，实现者需在两种机制间猜测；W5 的客户端 5s 超时只覆盖扩展侧行为，不能替代服务端行为定义。 | 写明机制与超期行为并补入错误矩阵（如「依赖下游环节超时自然满足、服务端不强制中断，超时由客户端按 channelUnreachable 呈现」或「服务端 deadline 到期中断并按 500 留痕」二选一）。 | New |
| R-00 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u3-capture-channels/functional-design/functional-spec.md > review findings table | The reviewer's findings table could not be read, so its rows are not listed here: aidlc/spaces/default/intents/261026-unified-library/construction/u3-capture-channels/functional-design/functional-spec.md#R-03: row has 7 cells, header declares 6: 1 unexpected extra cell(s) | Address the reviewer's findings as written below this table. | Unresolved |

**The reviewer's findings, as written:**

> #### Prior findings
>
> | ID | Severity | Location | Finding | Required action | Status |
> |---|---|---|---|---|---|
> | R-01 | Major | functional-spec.md > W4 / rules.md > BR3.7、BR3.6 / 契约接缝与增补落地 | C4 payload JSON 的 body/title/favicon 在桥接目标 C2 CapturePayload 中无去处，处置未规定、C2 增补未提，US5.2 正文链路在 C4→C2 边界断开。复核：BR3.10 + CaptureMultipart 暂存属性 + W4 第 2 步 + 错误矩阵行 + 接缝节 + 向 u2 的 C2 additive 增补请求（含降级兜底语义与 u7 code-generation 前落地时机）均已落地，落地前处置完整无歧义，断链风险显式移交 C2 owner。 | 写全 C4→C2 逐字段映射与扩展字段处置，并向 u2 提出 C2 additive 增补请求或显式记录丢弃限制。 | Resolved |
> | R-02 | Minor | entities.md > ImageStore / functional-spec.md > 契约接缝与增补落地 | ImageStore「同一实现」与 u2 ImageStoring、u4 ImageReading 两侧已交付协议签名不闭合，符合形状与 ImageResolution↔URL? 映射未写。复核：entities 钉死的 `store(_ bytes: Data, suggestedExt: String) throws -> String`、`resolve(_: String) -> URL?`、`thumbnailFileURL(for:) -> URL?`、`libraryLocation() -> URL?` 与两侧已交付代码逐字一致，resolved(URL)↔URL、missing↔nil 映射与「内部一律 ImageResolution」适配归属明确，rules 尾节与 spec 接缝节同步。 | 写明确切符合形状（含参数标签/返回类型）与映射。 | Resolved |
> | R-03 | Minor | entities.md > CaptureServer.start / functional-spec.md > W3 状态机 | `start() -> ChannelDirectory` 无法表达 W3 状态机的 degraded 终态（启动失败目录不写时返回什么未定义）。复核：新增 CaptureServerStartResult（running(ChannelDirectory)|degraded(reason)），start 签名、BR3.4 logic、W3 第 2 步、relationships（含 degraded 不写目录的 1→0..1 边）与十二实体摘要全部同步。 | start 结果形状改为可表达「通道关闭/降级」。 | Resolved |
> | R-04 | Minor | traceability.json > coverage > AC5.1.1 | OK 行 target 只写 "W3 + W4"，未指向 rules.md 任何 BRx.y。复核：target 已改为 "W3 + W4 + BR3.4/BR3.5/BR3.6/BR3.7"，四个 BR 均存在于 rules.md。 | target 补 BR 指向。 | Resolved |
> | R-05 | Minor | rules.md > BR3.6 / functional-spec.md > W3、W4 / 错误与降级矩阵 | 「服务端处理 ≤ 5s」只有预算陈述：达成机制与超期后果未定义，错误矩阵无对应行，规则不可直测。复核：BR3.6 升级为硬预算（每请求独立 Task + 5s 墙钟，超期取消在途工作、取消点在 upsert 前无半写 → 500 + 留痕），W4、错误矩阵「处理超 5s」行与 C4 增补的 500 描述（含预算超期取消）三处一致，可直接落测试。 | 写明机制与超期行为并补入错误矩阵。 | Resolved |
>
> #### New findings
>
> | ID | Severity | Location | Finding | Required action | Status |
> |---|---|---|---|---|---|

### Summary

五个 findings 全部复核为修复成立（复核依据已写入各行 Finding 列），且未引入新问题。R-01：新增 BR3.10 把落地前处置钉死为「解析后忽略、暂存 CaptureMultipart、不报错、Pulse debug 留痕、绝不私解析入库」，并向 u2 提出 C2 additive 增补请求（body/title/faviconData 可选字段，含降级兜底语义与「u7 code-generation 前落地」时机）——u3 实现者现在有完整无歧义的解析行为，US5.2 断链风险已显式移交 C2 owner，且增补语义与 C1 LibraryItem.body/title/imageFileRef 字段一一对得上。R-02：entities ImageStore.store 约束钉死的符合形状与 u2 侧 `ImageStoring`、u4 侧 `ImageReading` 已交付代码逐字一致，resolved(URL)↔URL、missing↔nil 映射与「内部一律 ImageResolution」的适配归属明确，组合根替换路径可直接落地。R-03：CaptureServerStartResult（running|degraded）实体落地，start 签名、BR3.4、W3、relationships 与十二实体摘要全部同步，状态机与实体形状闭合。R-04：AC5.1.1 target 已含 BR3.4/BR3.5/BR3.6/BR3.7，均存在于 rules.md。R-05：5s 硬预算机制（独立 Task + 墙钟计时、取消点在 upsert 前无半写 → 500 + 留痕）在 W4、错误矩阵与 C4 增补 500 描述三处一致，规则可直接落测试。修复过程中顺带核查的边界（取消与 upsert 的毫秒级竞态、扩展字段类型不匹配的微边缘、派生 ER 视图的简化省略）均在设计粒度容差内且不产生实现歧义或数据破坏路径。第 1 轮全部结论维持，本轮无新发现，设计达到可交接实现状态。
