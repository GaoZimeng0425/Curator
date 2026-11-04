## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-31T06:25:56Z
**Iteration:** 1
**Verdict Dictated:** no

### Scope and Method

- 评审对象：u7-browser-extension functional-design 三件（functional-spec.md、frontend-components.md、traceability.json）；问答文件已读（Q1=B 配对 token 独立生命周期、Q2=A C2 增补本 Bolt 内落地，汇总确认 Looks correct）。
- 证据基线：HEAD 4cd7d73。逐条对照 C4 契约全文（contract-summary.md:95-137）、stories AC5.1.1/5.1.2/5.2.1/5.2.2、FR3.1/FR3.2/FR1.5、NFR7、unit-of-work U7 节与 story-map（US5.1/5.2→U7）、DESIGN.md ExtensionPopup、三个集成点代码（CaptureServer.swift、CaptureService.swift、MultipartParser.swift）。
- 设计阶段无代码可跑，验证方式为契约-代码-规格三方交叉核对，全部发现均给出可复核的 file:line。未读其它单元 construction 目录；NFR7.9（token 控制集，u3 NFR 阶段产物）经共享审计记录与 CaptureServer.swift:15-27 交叉印证。
- 已核实为准确的关键声明（非发现）：200 wire item 四字段子集与 CaptureServer.outcomeBody（L532-537：canonicalKey/type/title/url）一致；u3 解析器已按 BR3.10 暂存 body/title/favicon（MultipartParser.swift:7-13、104-117、267-290）；恒定时间比对（L31-41）与 401 同构（L48-57、222-224）结构对 pairToken 第二凭据增补兼容；CaptureService.submit 现结构与可选 body/title/favicon 增补相容（title/favicon 已有覆盖点 L163-167）；traceability upstream_ids 与 story-map 完全一致；「仅 127.0.0.1 目的地」合于 NFR7 与回环约束；「打开 Curator」浏览器侧不拉起的 v1 取舍如实声明；W2 失败态与 AC5.1.2「不排队不静默丢」同语义（对 ShareExtension 同语义断言仅经共享契约 C4 核对，未读 u4 制品）。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P1 | functional-spec.md:13；frontend-components.md:41 | 配对校验定为 POST /health，与 C4 契约 GET /health（contract-summary.md:120）及 CaptureServer.swift:226-233 路由（仅 ("GET","/health")，POST 落 default→404）直接冲突；照此实现配对校验永远收 404，W1 整条流不可用，且 404 不在错误矩阵内 | 两处同步改为 GET /health 携 X-Curator-Token 头：200=配对成功、401=串无效 | New |
| R-02 | P2 | functional-spec.md:19；frontend-components.md:19,36 | 客户端提交超时定为 5s，与 C4「客户端（popup）2s 超时即失败态（M5）」（contract-summary.md:123）矛盾；且与服务端 5s 硬预算（CaptureServer.swift:391）相等，客户端几乎总是先等服务端 500 而非自行超时，超时语义退化 | 对齐 C4 的 2s；若坚持 5s 须在契约接缝显式提出 C4 amendment 并给理由 | New |
| R-03 | P2 | functional-spec.md:11,47；frontend-components.md 全文 | 主应用设置页「扩展配对」区（host:port+配对码展示、一键复制、重置配对）为 Swift 侧 UI，但 u7 实现约束为独立 npm 构建 extension/ 不入 Xcode 工程（unit-of-work U7 节），frontend-components 仅覆盖 wxt 组件，契约接缝也只把「重置配对入口」挂 u3 名下——该 UI 的实现归属与构建边界无人认领，code-gen 无法落地 | 在契约接缝明确归属（如 u7 Bolt 顺带 Swift 侧小改，比照 u3/u2 先例一句话钉死），并补最小组件/状态/交互描述（含重置配对确认） | New |
| R-04 | P2 | frontend-components.md:15,23-24 | 声明的权限最小集交付不了 W3：content/ 若为静态 content script 则 manifest 需全站 matches（宽 host 授权），与「host 权限仅 http://127.0.0.1:*」自相矛盾；若走按需注入（activeTab 临时授权）则权限集缺 scripting——两条路均不闭合 | 钉死正文提取注入方式：按需注入则补 scripting 权限（零常驻 host），静态声明则如实写 matches 范围并说明可接受性 | New |
| R-05 | P3 | functional-spec.md:27；MultipartParser.swift:12,277 | favicon wire 形态未定：u3 暂存字段为 String（favicon: String?），规格写「favicon 字节走 ImageStoring 落盘」，字节如何进 JSON 字符串（base64/data URI）未说明；扩展侧 favicon 与服务端补抓 favicon 的优先级也未定 | 一句话钉死编码（建议 base64）与优先级（建议扩展侧值优先，与 title 一致） | New |
| R-06 | P3 | functional-spec.md:18；CaptureTypeInference.swift:22-23 | 「纯展示预填，最终权威在服务端」与实况有张力：infer() 对 suggestedType 原样采信，若扩展把 TS 推断结果作为 suggestedType 发送，事实权威在客户端，措辞失真 | 明确 popup 是否发送 suggestedType：不发则措辞成立；发送则改写权威表述 | New |
| R-07 | P3 | functional-spec.md:16-21；frontend-components.md:30；contract-summary.md:120 | C4 对 /health 的文档化用法是「popup 打开时连通性探测」，规格未安排 popup 打开时预探——「Curator 未运行」只能等提交超时才呈现 | 补一句 popup 打开即 GET /health 预探（200/401 区分未运行与配对失效），或声明不做并给理由 | New |
| R-08 | P3 | frontend-components.md:37 对 functional-spec.md:19 | existing/created「文案区分」与「✓ 自动关」叠加后无展示窗口：自动关若即时，区分文案用户不可见 | 钉一个成功态最短停留时长（如约 1s）再自动关，或去掉文案区分 | New |
