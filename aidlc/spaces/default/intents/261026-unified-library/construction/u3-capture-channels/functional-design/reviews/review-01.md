## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-29T12:47:58Z
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | functional-spec.md > W4 / rules.md > BR3.7、BR3.6 / 契约接缝与增补落地 | C4 契约规定 multipart 的 payload JSON 文本字段为 source/value/suggestedType/note/tags/body(正文)/title/favicon，而 W4 第 3 步与 BR3.7 的桥接目标 C2 CapturePayload（契约 C2 schema 仅 source/value/imageBytes/suggestedType/note/tags/comboItems/purpose）没有 body/title/favicon 三个字段。设计未规定这三个字段在服务端的处置（丢弃/拒绝/保留透传），「C4 additive 增补请求」节也只提了 500 与 /health 鉴权，未提 C2 增补。后果：(a) u3 服务端实现者必须自行决定反序列化严格度与这三个字段的行为；(b) US5.2「正文随提交协议携带」到 C1 LibraryItem.body 的端到端路径在 C4→C2 边界断开（title/favicon 同理），且要等 u7 落地时才会暴露——届时 u3 已按猜测实现。 | 在 W4/BR3.6/BR3.7 写全 C4→C2 的逐字段映射，并显式声明非 C2 字段的处置；同时在「增补请求」节向 u2 提出 C2 additive 增补（body/title/favicon 透传进 CapturePayload），或明确声明 v1 丢弃这些字段并把该限制记录为 u7 的依赖前提。 | New |
| R-02 | Minor | entities.md > ImageStore / functional-spec.md > 契约接缝与增补落地 | 「ImageStore 同一实现 u2 ImageStoring + U4 ImageReading」的声明与两侧已交付代码形状不闭合：u4 ImageReading 要求 `resolve(_:) -> URL?`、`thumbnailFileURL(for:) -> URL?`，而 entities 声明 `resolve/thumbnailFileURL: (ImageFileRef) -> ImageResolution`（参数类型、标签、返回类型均不同）；u2 ImageStoring.store 返回 `String`，entities 返回 `ImageFileRef`。用重载并存、独立适配器还是修订 entities 形状未说明；ImageResolution（resolved/missing）↔ URL?（非 nil/nil）的映射也未写。组合根替换 PlaceholderImageReading 的意图明确，但实现者需自行猜出符合形状。 | 在 C3 增补落地节（或 entities）写明 ImageStore 满足两协议的确切方法形状与 ImageResolution↔URL? 的映射，或明确适配层的存在与归属。 | New |
| R-03 | Minor | entities.md > CaptureServer.start / functional-spec.md > W3 状态机 | `start: () -> ChannelDirectory` 与 W3 状态机不一致：starting 遇端口耗尽/启动异常进入 degraded（目录不写）是合法终态，但该签名无法表达「启动失败、无目录可返回」——失败时返回 nil、抛错还是返回带降级标记的结果未定义，实现者只能自行改造签名，违反「实体属性足以承载状态机」的一致性要求。 | 将 start 的结果形状改为可表达「通道关闭/降级」（如 `ChannelDirectory?` 或含 degraded 的结果类型），并与 W3 状态机、错误矩阵对齐。 | New |
| R-04 | Minor | traceability.json > coverage > AC5.1.1 | AC5.1.1 的 OK 行 target 为「W3 + W4（协议端…）」，未指向 rules.md 中任何 BRx.y；阶段规范要求每个 OK 行 target 命名一个或多个存在于 rules.md 的 BR ID（该行本可指向 BR3.4/BR3.5）。其余六行均合规，仅此行缺。 | 将 target 修订为如「W3 + W4 + BR3.4/BR3.5」。 | New |
| R-05 | Minor | rules.md > BR3.6 / functional-spec.md > W3、W4 / 错误与降级矩阵 | 「服务端单请求处理 ≤ 5s」仅作为预算陈述：达成机制（依赖 u2 各环节自身超时自然满足，还是服务端设强制 deadline 中断 submit）与超期后果（返回什么状态、是否留痕）均未定义，错误矩阵也没有对应行。规则按现状不可直测，实现者需在两种机制间猜测；W5 的客户端 5s 超时只覆盖扩展侧行为，不能替代服务端行为定义。 | 写明机制与超期行为并补入错误矩阵（如「依赖下游环节超时自然满足、服务端不强制中断，超时由客户端按 channelUnreachable 呈现」或「服务端 deadline 到期中断并按 500 留痕」二选一）。 | New |

### Summary

u3 的功能设计整体质量高：三制品在图片面（Q2=A 收录时同步缩略图、失败回落原图、读取面永不抛错）与扩展面（Q1=A 即时失败原因 +「打开 Curator」、零队列零缓存零自动重试、单次 POST）上相互一致且忠实落地两个已答问题；C4 的 401/400/413 与 200(existing) 语义、/health 显式鉴权与 500 的 additive 增补处理得当，10MB 上限正确归属 C4 而非 C3；「服务端零业务、识别/判重全在 u2」的转接表述与 u2 已交付 CaptureService（挂点协议、invalidImage 映射、upsert 恰一次）吻合；traceability 的 upstream_ids 完整覆盖 story-map 分派给 u3 的全部 7 个 AC，N/A 行归属清晰。但存在一个必须在实现前闭合的 Major 接缝缺口：C4 契约的 payload JSON 携带 body/title/favicon，而桥接目标 C2 CapturePayload 无这三个字段，设计既未规定其处置也未提出 C2 additive 增补请求，使 u3 服务端解析行为无据可依、US5.2 的正文链路在 C4→C2 边界断开且要到 u7 落地才暴露。另有四处 Minor：ImageStore 同时满足 u2/u4 两侧已交付协议的确切符合形状未钉死（ImageResolution vs URL?）、CaptureServer.start 签名无法表达 degraded 终态、AC5.1.1 的 OK 行缺 BRx.y 指向、服务端 ≤5s 的执行机制与超期行为未定义。闭合 R-01 并顺手处理四个 Minor 后，本设计即可 READY。
