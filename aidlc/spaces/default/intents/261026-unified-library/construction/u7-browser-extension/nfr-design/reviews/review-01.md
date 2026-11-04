## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-31T07:57:08Z
**Iteration:** 1
**Verdict Dictated:** no

### 核验基线

- 评审对象：u7-browser-extension `nfr-design/` 四件（security-design.md 为 review artifact，另核 performance-design.md、logical-components.md、traceability.json）。
- 对照面：本单元 nfr-requirements 三件、functional-design 两件、inception/contract-design/contract-summary.md（C2/C4）；集成点代码 Curator/CaptureChannels/CaptureServer.swift、Curator/Capture/CaptureService.swift、Curator/CaptureChannels/MultipartParser.swift；另做最小事实核验 grep（ChannelDirectoryStore 写盘模式、ItemDraft 字段、既有测试套件名、SettingsView 存在性）。本轮为对抗性第 1 轮，无前次发现。

### 逐项核验结论（证据）

1. traceability：upstream_ids 五铸号（NFR2.4/3.6/6.4/7.10/7.11）与 nfr-requirements 两表逐一相符，全 OK；五个 target 均指向设计文件真实小节（performance-design「popup 即时性」「正文提取」、security-design「可访问性」「网络面收敛」「pairToken 双凭据」），无虚指。
2. NFR2.4：同步元数据先行（chrome.tabs 零网络）→ 异步 GET /health 预探不阻塞 → 2s AbortController（C4 M5）三要素齐；验证设计与需求验证列（popupState 状态机断言＋fake timers 计时）对应。
3. NFR3.6：进程隔离（scripting.executeScript 在页面进程执行 Readability）＋3s Promise.race 双路径 fake timers——方案与需求一致；测试枚举有一处遗漏见 Findings。
4. NFR6.4：popupState 每态 ariaLive 文案 key 的 vitest 映射断言＋原生控件＋体感键盘走查，与需求验证列一致。
5. NFR7.10：目的地白名单代码层断言（mock fetch 校验 URL.host）、favicon data: 豁免定性、manifest host 权限仅 `http://127.0.0.1:*`（无 all_urls/cookies/webRequest）——三要素齐；豁免在断言机制中的落法见 Findings。
6. NFR7.11 与 CaptureServer 既有结构兼容性（亲核）：`authorized()`（CaptureServer.swift:198-202）单点鉴权，401 唯一字节构造（HTTPResponses.unauthorized() :68-70，路由处 :222-224 单出口）——「双凭据各自恒定时间比对、任一命中即过、401 同构字节级一致」在既有结构上加性成立，「既有 401/常量时间语义零破坏」声明可证。「channel.json 同目录同模式（0600 原子写）」经 ChannelDirectoryStore.swift:47-56 实证（.atomic 写后显式收回 0o600）；「重置失效＝比对只读当前文件（现读）」与 SC-1「现读」自洽。
7. SC-1..4 与 fd 契约接缝/T6 一致：T6 三项展开为四组件无矛盾；SC-4 相容性实证——ItemDraft 已有 `body: String?`/`title`/`imageFileRef`（Curator/Models/LibraryItem.swift:49-59，body 默认 nil），title 覆盖点在 baseDraft/fetchMetadata（CaptureService.swift:128-176），favicon 落盘点 storeFaviconIndependently（:179-187），MultipartParser.CaptureMultipart 已按 BR3.10 暂存 body/title/favicon（MultipartParser.swift:7-13）——增补仅剩 CapturePayload→ItemDraft 接线，全是既有覆盖点＋可选字段。
8. 组件边界：EC-1..6 与 frontend-components 层级一一对应（popupState/captureClient/pairing/typeInference/content 提取器/UI）；测试边界表无虚构套件名——CaptureServerTests（CuratorTests/CaptureServerTests.swift:109）、CaptureServiceTests（CuratorTests/CaptureServiceTests.swift:115）均既有；SettingsView 既有（Curator/Views/SettingsView.swift:3）。produces_kinds（ui）应产三件（performance/security/logical-components）齐、不应产三件（scalability/reliability/observability）正确未产。
9. 设计阶段约束：两份设计文件零代码块，无实现级代码。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Minor | nfr-design/performance-design.md:19；nfr-design/logical-components.md:34 | NFR3.6 验证列三件自动测试中「提取函数纯 JS 单测（静态 HTML fixture）」未进入验证设计与测试边界表——EC-5 只列「3s guard 双路径（fake timers）」，该件向 code-generation 传递时会静默丢失 | EC-5 覆盖行补「静态 HTML fixture 提取单测」，或一句明示该件由 guard 双路径用例的 fixture 承载 | New |
| R-02 | Minor | nfr-design/security-design.md:14-15 | 「captureClient/pairing 为唯一 fetch 出口」与 favicon 转 base64 必然产生的非回环 fetch 并存；同节虽定性为「唯一豁免」，但 NFR7.10 要求「记入目的地断言的豁免清单」——断言机制（favicon 转换取独立出口或断言白名单条目）未落，「唯一出口」表述与豁免并存有张力 | 写明豁免清单的测试形态（favicon fetch 单独出口并列为断言套件白名单条目），「唯一 fetch 出口」改为「唯一通用出口＋显式豁免」 | New |
| R-03 | Minor | nfr-design/security-design.md:7 | NFR7.11 括注机制为「服务端删除 pair.json 并在下一次比对拒绝」，设计取 fd W1.2「轮换」语义（重新生成＋原子替换）——旧值立即失效保证等价且由 SC-1「现读」支撑，但与 nfr-requirements 字面分歧未标注 | 加一句对齐说明（设计选择轮换、失效保证等价、优于删除后无法即时再配对），或回改 nfr-requirements 括注措辞 | New |
| R-04 | Minor | nfr-design/security-design.md:5-10 | NFR7.11「不写入扩展可读之外的任何日志」在设计中只覆盖扩展侧（不进 console.log/不随日志外发），Swift 侧（CaptureLogging/PulseCaptureLog 路径）无对应设计句——既有代码确不日志 token，但新增凭据的日志卫生应显式声明 | pairToken 节补一句「Swift 侧日志不含 pairToken（沿主 token 既有口径）」 | New |

### 判决说明

四条均为 Minor（验证枚举完整性与上下游措辞对齐），不动摇任一 NFR 的方案正确性、代码接缝相容性与 traceability 有效性。五铸号全覆盖且 target 实指；代码侧四项关键声明（401 同构结构、ItemDraft 既有字段、channel.json 0600 原子模式、测试套件名）经亲读/grep 全部实证为真。愿意为该设计背书；四条建议随实现前顺手闭合。
