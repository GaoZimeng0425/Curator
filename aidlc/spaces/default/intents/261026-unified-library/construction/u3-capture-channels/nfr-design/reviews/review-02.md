## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T11:21:47+08:00
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | security-design.md「请求处理预算与解析设计」5s 竞速段（连带 logical-components C-3、traceability NFR2.3） | 「超期 cancel()——fetch（async、协作取消）被中断而 upsert（同步原子段）尚未进入，天然无半写」与已交付 u2 代码不兼容：`Curator/Capture/CaptureService.swift` 的 `fetchMetadata` 捕获块把抓取期一切错误（含 CancellationError / `URLError(.cancelled)`）吞成元数据降级并继续执行到 upsert；`.imageData` 路径的 `storeImageBytes` 与 upsert 全同步、不响应取消；且 TaskGroup 结构化语义要求子任务终态后才返回——实际可观察行为是「客户端已收 500、条目仍被写库」（或 500 被迟到写库拖住），两方向都违背 BR3.6/NFR2.3 的「无半写」。T7① 以「注入慢编排」断言取消在 upsert 前——mock 编排会尊重取消而真实 CaptureService 不会，测试缝恰好掩盖真行为（虚假覆盖）。 | 二选一，并同步修 functional-spec 错误矩阵与 T7① 断言口径：(a) 向 u2 提 additive 增补请求——`fetchMetadata` 对取消类错误重抛（不吞成降级）、`submit` 在 upsert 前挂取消检查，u3 据此重写取消点声明；或 (b) 保留现机制但改语义为「超时 500 = 结果未知、可能迟到写库，重试由 canonicalKey 判重收敛 existing」，并让 T7① 用真实 CaptureService + 会吞取消错误的慢 fetcher 暴露真实行为。 | Resolved (reviewer) |
| R-02 | Minor | logical-components.md「测试边界」节；traceability.json NFR6.2 行 | 测试边界节只落了 T7①②③⑤ 四类锚点：缺 T7④（portProvider 注入已占用端口×重试上限 → degraded，断言进程内 C2 直调照常）与 T7⑥（ShareFailureReason → 文案/动作映射纯函数单测）。traceability NFR6.2 的 target 声称由「测试边界节的 C-5 行」承载，但该行只有五路失败注入（⑤），不含 ⑥——轻度虚假覆盖；NFR5.2 引用的 T7④ 断言同样未出现在测试边界节。 | 测试边界节补两行锚点（④ degraded 注入 + 进程内直调照常；⑥ 失败态映射纯函数单测），并修正 traceability NFR6.2/NFR5.2 target 使其指向实际存在的锚点。 | Resolved (reviewer) |
| R-03 | Minor | security-design.md「请求处理预算与解析设计」413 句 | 「image 部件流式累计字节计数，>10MB 即断连接（413，不落盘）」未定序：若先断连接再回 413，客户端 URLSession 收到的是连接层错误，扩展侧将呈现 appNotRunning/channelUnreachable 而非 serverRejected(413)，违背错误矩阵与 C4 契约的 413 语义（「提示换图」路径不可达）。 | 明确顺序为「停止读取/缓冲 → 发送 413 响应 → 再关闭连接」，保证状态码先于断连可达客户端。 | Resolved (reviewer) |
| R-04 | Minor | security-design.md「通道准入设计」目录文件句 | 「`FileManager.write(to: .atomic)`」API 名不实：原子写是 `Data.write(to:options:)` 的 `.atomic` 选项，`FileManager` 没有 `write(to:)` 方法；实现者按字面检索会找不到该符号。 | 更正为 `try data.write(to: url, options: .atomic)`（Data 为接收者）。 | Resolved (reviewer) |
| R-05 | Minor | security-design.md「请求处理预算与解析设计」vs 上游镜像文本：functional-design/rules.md BR3.6（正文+摘要）、functional-design/functional-spec.md W4 第 4 步与错误矩阵「处理超 5s」行、nfr-requirements/security-requirements.md NFR2.3、nfr-requirements/tech-stack-decisions.md T7①、nfr-requirements/traceability.json NFR2 行 | 修订后的 5s 新语义只落在 nfr-design 三件内，未向上游镜像传播或显式取代：上述五处仍写「取消点（落）在 upsert 前（无半写）」，与修订后 security-design「取消不保证赶在 upsert 之前」正面冲突。其中 tech-stack T7①「5s 预算以注入慢编排断言取消在 upsert 前」是实现者直接照写的验证锚——按原文写测试会重现 R-01 指出的断言不可达/虚假覆盖。机制本身不受影响（后阶段、更具体的 nfr-design 语义为准），属文档传播缺口，不阻断实现。 | 在 security-design 该节加一句显式取代声明（点名上述五处「取消在 upsert 前」措辞以本节「upsert 原子性保无半写 + 500 两可终态」语义为准），或在进入 code-gen 前按流程重开修订 tech-stack T7① 与 security-requirements NFR2.3 行；同目录 nfr-design-questions.md 的汇总确认属生成期问答记录，可不回写。 | New |

> R-01 Reviewer note: （第 1 轮）「天然无半写」论断与已交付 u2 `CaptureService.submit` 取消-降级语义不兼容，T7①「注入慢编排断言取消在 upsert 前」构成虚假覆盖。复核：已如实改写——删除原论断；新语义为超期 `cancel()` + 立即 500；明示「取消不保证赶在 upsert 之前（u2 现实现把取消并入降级继续完成 upsert，imageData/upsert 为同步段）」；「客户端收 500 但条目已完整入库」为合法终态；无半写改由 C1 upsert 原子性保证（与取消时机无关，单条 upsert 要么完整要么未发生）；收敛出口=重试经 C2 find 判重 → 200 existing（FR2.5）；不向 u2 提增补并留痕理由。该语义与对 `Curator/Capture/CaptureService.swift` 的逐行核对一致，「每请求独立 Task」使「立即回 500」可实现；logical-components 测试边界 T7① 已改两可断言（必得 500；条目要么不存在要么完整），traceability NFR2.3 与 NFR 方案落点行同步。; Required action: （原要求）改为真实成立的守卫或如实改语义并同步测试口径——已按 (b) 落地。

> R-02 Reviewer note: （第 1 轮）测试边界节缺 T7④/⑥ 锚点，NFR6.2 target 引用不实（轻度虚假覆盖）。复核：测试边界节已重写为对齐 T7①-⑥ 全锚点——④（端口分配器注入已占用端口×重试上限强制 degraded、进程内 C2 直调照常）与⑥（ShareFailureReason → 文案/动作映射纯函数单测）均实际在场；traceability NFR6.2 改指「T7⑥ + C-5 职责」，指向真实存在的锚点，虚假覆盖消除。; Required action: （原要求）补两行锚点并修 target 指向——已落地。

> R-03 Reviewer note: （第 1 轮）「即断连接（413）」未定序，客户端可能收连接层错误而非 413。复核：已改为「>10MB **先回 413 再关连接**（定序保证客户端收到 413 呈现 serverRejected，而非断连呈现 channelUnreachable）」，顺序与理由均钉死。; Required action: （原要求）明确定序——已落地。

> R-04 Reviewer note: （第 1 轮）`FileManager.write(to: .atomic)` API 名不实（FileManager 无 write(to:)）。复核：已更正为 `Data.write(to:options: .atomic)`，接收者与选项名实相符。; Required action: （原要求）更正 API 名——已落地。

### Summary

第 2 轮复检（revision review）。第 1 轮四项 findings 全部复核为修复成立：R-01 的修复不是措辞修补而是语义纠正——5s 竞速的新口径（立即 500、取消不保证赶在 upsert 前、500-但已入库为合法终态、无半写由 C1 upsert 原子性承载、重试经判重收敛）与已交付 u2 `CaptureService.submit` 的真实行为逐行兼容，测试锚改为两可断言，虚假覆盖消除；R-02 测试边界 T7①-⑥ 全锚点齐备且 traceability NFR6.2 指向真实；R-03 413 定序钉死；R-04 API 名实相符。机制层面（token 准入、回环绑定、multipart 状态机、原子写、降级生命周期）与第 1 轮核查结论一致，无新引入问题。唯一新发现 R-05（Minor）：新语义未同步到上游五处镜像文本（以 T7① 验证锚最尖锐），不阻断实现，加显式取代声明或按流程重开对应行即可闭合。设计达到可交接实现状态。Verdict: READY。
