## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T11:03:29+08:00
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | security-design.md「请求处理预算与解析设计」5s 竞速段（连带 logical-components C-3、traceability NFR2.3） | 「超期 cancel()——fetch（async、协作取消）被中断而 upsert（同步原子段）尚未进入，天然无半写」与已交付 u2 代码不兼容：`Curator/Capture/CaptureService.swift` 的 `fetchMetadata` 捕获块把抓取期一切错误（含 CancellationError / `URLError(.cancelled)`）吞成元数据降级并继续执行到 upsert；`.imageData` 路径的 `storeImageBytes` 与 upsert 全同步、不响应取消；且 TaskGroup 结构化语义要求子任务终态后才返回——实际可观察行为是「客户端已收 500、条目仍被写库」（或 500 被迟到写库拖住），两方向都违背 BR3.6/NFR2.3 的「无半写」。T7① 以「注入慢编排」断言取消在 upsert 前——mock 编排会尊重取消而真实 CaptureService 不会，测试缝恰好掩盖真行为（虚假覆盖）。 | 二选一，并同步修 functional-spec 错误矩阵与 T7① 断言口径：(a) 向 u2 提 additive 增补请求——`fetchMetadata` 对取消类错误重抛（不吞成降级）、`submit` 在 upsert 前挂取消检查，u3 据此重写取消点声明；或 (b) 保留现机制但改语义为「超时 500 = 结果未知、可能迟到写库，重试由 canonicalKey 判重收敛 existing」，并让 T7① 用真实 CaptureService + 会吞取消错误的慢 fetcher 暴露真实行为。 | New |
| R-02 | Minor | logical-components.md「测试边界」节；traceability.json NFR6.2 行 | 测试边界节只落了 T7①②③⑤ 四类锚点：缺 T7④（portProvider 注入已占用端口×重试上限 → degraded，断言进程内 C2 直调照常）与 T7⑥（ShareFailureReason → 文案/动作映射纯函数单测）。traceability NFR6.2 的 target 声称由「测试边界节的 C-5 行」承载，但该行只有五路失败注入（⑤），不含 ⑥——轻度虚假覆盖；NFR5.2 引用的 T7④ 断言同样未出现在测试边界节。 | 测试边界节补两行锚点（④ degraded 注入 + 进程内直调照常；⑥ 失败态映射纯函数单测），并修正 traceability NFR6.2/NFR5.2 target 使其指向实际存在的锚点。 | New |
| R-03 | Minor | security-design.md「请求处理预算与解析设计」413 句 | 「image 部件流式累计字节计数，>10MB 即断连接（413，不落盘）」未定序：若先断连接再回 413，客户端 URLSession 收到的是连接层错误，扩展侧将呈现 appNotRunning/channelUnreachable 而非 serverRejected(413)，违背错误矩阵与 C4 契约的 413 语义（「提示换图」路径不可达）。 | 明确顺序为「停止读取/缓冲 → 发送 413 响应 → 再关闭连接」，保证状态码先于断连可达客户端。 | New |
| R-04 | Minor | security-design.md「通道准入设计」目录文件句 | 「`FileManager.write(to: .atomic)`」API 名不实：原子写是 `Data.write(to:options:)` 的 `.atomic` 选项，`FileManager` 没有 `write(to:)` 方法；实现者按字面检索会找不到该符号。 | 更正为 `try data.write(to: url, options: .atomic)`（Data 为接收者）。 | New |

### Summary

九行 NFR 到机制的映射总体成立：token 准入（SecRandomCopyBytes 轮换 + 定长摘要 XOR 常量时间比对 + 401 同构）、回环绑定（requiredLocalEndpoint + portProvider/submitter 双接缝）、multipart 白名单状态机、图片原子写与缩略图回落、degraded 生命周期均可在本单元内落地；ImageStoring/ImageReading 形状与 u2 `CaptureService.swift`、u4 `GallerySeams.swift` 已交付协议逐字一致，十二实体到六组件映射闭合，traceability 九行 target 均指向实存小节，无 TBD。唯一的实质阻断是 R-01（Major）：5s 竞速的核心论断「天然无半写」与已交付 u2 submit 的取消-降级语义正面冲突——取消在 fetch 处被吞成降级后编排继续写库，且「注入慢编排」的测试缝会掩盖这一真行为，机制必须改为真实成立的守卫（u2 additive 增补）或如实改写为「结果未知 + 判重收敛」语义。R-02/R-03/R-04 为可直接修补的小缺口（测试锚点缺两行、413 与断连顺序未定序、一处 API 名不实）。修 R-01 并顺手清三处 Minor 后即可进下一轮。
