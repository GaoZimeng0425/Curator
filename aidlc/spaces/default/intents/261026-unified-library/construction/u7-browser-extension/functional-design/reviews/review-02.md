## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-31T06:36:05Z
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P1 | functional-spec.md:13；frontend-components.md:41 | 配对校验定为 POST /health，与 C4 契约 GET /health（contract-summary.md:120）及 CaptureServer.swift:226-233 路由（仅 ("GET","/health")，POST 落 default→404）直接冲突；照此实现配对校验永远收 404，W1 整条流不可用，且 404 不在错误矩阵内 | 两处同步改为 GET /health 携 X-Curator-Token 头：200=配对成功、401=串无效 | Unresolved |
| R-02 | P2 | functional-spec.md:19；frontend-components.md:19,36 | 客户端提交超时定为 5s，与 C4「客户端（popup）2s 超时即失败态（M5）」（contract-summary.md:123）矛盾；且与服务端 5s 硬预算（CaptureServer.swift:391）相等，客户端几乎总是先等服务端 500 而非自行超时，超时语义退化 | 对齐 C4 的 2s；若坚持 5s 须在契约接缝显式提出 C4 amendment 并给理由 | Resolved (reviewer) |
| R-03 | P2 | functional-spec.md:11,47；frontend-components.md 全文 | 主应用设置页「扩展配对」区（host:port+配对码展示、一键复制、重置配对）为 Swift 侧 UI，但 u7 实现约束为独立 npm 构建 extension/ 不入 Xcode 工程（unit-of-work U7 节），frontend-components 仅覆盖 wxt 组件，契约接缝也只把「重置配对入口」挂 u3 名下——该 UI 的实现归属与构建边界无人认领，code-gen 无法落地 | 在契约接缝明确归属（如 u7 Bolt 顺带 Swift 侧小改，比照 u3/u2 先例一句话钉死），并补最小组件/状态/交互描述（含重置配对确认） | Resolved (reviewer) |
| R-04 | P2 | frontend-components.md:15,23-24 | 声明的权限最小集交付不了 W3：content/ 若为静态 content script 则 manifest 需全站 matches（宽 host 授权），与「host 权限仅 http://127.0.0.1:*」自相矛盾；若走按需注入（activeTab 临时授权）则权限集缺 scripting——两条路均不闭合 | 钉死正文提取注入方式：按需注入则补 scripting 权限（零常驻 host），静态声明则如实写 matches 范围并说明可接受性 | Resolved (reviewer) |
| R-05 | P3 | functional-spec.md:27；MultipartParser.swift:12,277 | favicon wire 形态未定：u3 暂存字段为 String（favicon: String?），规格写「favicon 字节走 ImageStoring 落盘」，字节如何进 JSON 字符串（base64/data URI）未说明；扩展侧 favicon 与服务端补抓 favicon 的优先级也未定 | 一句话钉死编码（建议 base64）与优先级（建议扩展侧值优先，与 title 一致） | Resolved (reviewer) |
| R-06 | P3 | functional-spec.md:18；CaptureTypeInference.swift:22-23 | 「纯展示预填，最终权威在服务端」与实况有张力：infer() 对 suggestedType 原样采信，若扩展把 TS 推断结果作为 suggestedType 发送，事实权威在客户端，措辞失真 | 明确 popup 是否发送 suggestedType：不发则措辞成立；发送则改写权威表述 | Resolved (reviewer) |
| R-07 | P3 | functional-spec.md:16-21；frontend-components.md:30；contract-summary.md:120 | C4 对 /health 的文档化用法是「popup 打开时连通性探测」，规格未安排 popup 打开时预探——「Curator 未运行」只能等提交超时才呈现 | 补一句 popup 打开即 GET /health 预探（200/401 区分未运行与配对失效），或声明不做并给理由 | Resolved (reviewer) |
| R-08 | P3 | frontend-components.md:37 对 functional-spec.md:19 | existing/created「文案区分」与「✓ 自动关」叠加后无展示窗口：自动关若即时，区分文案用户不可见 | 钉一个成功态最短停留时长（如约 1s）再自动关，或去掉文案区分 | Resolved (reviewer) |

> R-01 Reviewer note: 修复只落到 functional-spec.md:13 与 frontend-components.md:13,21,43（均已 GET /health），但 frontend-components.md:49「API 集成点（C4 消费）」仍写「POST /health（配对校验）」——与同文件 13/43 行自相矛盾，且与 C4（contract-summary.md:120-121 仅 get）及 CaptureServer.swift:226-233 冲突：服务端路由仅 (GET, /health)，POST /health 落 default→404；又因鉴权先于路由（CaptureServer.swift:222-224），token 有效也得 404、无效得 401，该检查永远不可能返回 200。此节正是实现者接线所据，按此实现配对必败。修法：该行动词改 GET。

> R-02 Reviewer note: functional-spec.md:20 与 frontend-components.md:22,44 均 2s，且注明「短于服务端 5s 硬预算、不与服务端竞速」；与 C4 口径一致（contract-summary.md:122：客户端 popup 2s 超时 M5，服务端 ≤5s）。

> R-03 Reviewer note: functional-spec.md:11 明确「实现归属=u7 Bolt 顺带 Swift 侧小改（SettingsView 增配对区）」，契约接缝 functional-spec.md:50 再锚定；frontend-components.md:32 补齐最小组件描述（配对码展示/一键复制/重置配对含确认弹层）。unit-of-work.md:51 的「独立 npm 构建 extension/」约束构建方式而非仓库写入边界，不构成冲突。

> R-04 Reviewer note: 注入方式钉死：activeTab+scripting 按需注入（functional-spec.md:26；frontend-components.md:16,18-19）。权限集闭合：activeTab、scripting、storage、contextMenus，host 仅 http://127.0.0.1:*（frontend-components.md:27-29）。按钮/右键菜单触发均授予 activeTab，scripting.executeScript 可注入活动标签页，W3 可交付。

> R-05 Reviewer note: 编码钉死 base64 字符串（functional-spec.md:27），与 MultipartParser.swift:12 暂存字段 favicon: String? 兼容；优先级钉死「title/favicon 扩展侧值优先」（functional-spec.md:28），解码走既有 ImageStoring 落盘（对应 CaptureService.swift:165-166 storeFaviconIndependently 既有机制）。

> R-06 Reviewer note: 已明确 popup 纯展示、不作为 suggestedType 发送，类型判定权威在服务端 infer（functional-spec.md:19,51）。

> R-07 Reviewer note: popup 打开即 GET /health 预探，三态区分 200 正常 / 401 配对失效 / 请求失败=未运行（functional-spec.md:15；frontend-components.md:11,43）；与 C4 对 /health 的文档化用法一致（contract-summary.md:121「连通性探测（popup 打开时）」）。

> R-08 Reviewer note: 成功态钉死「✓ 展示约 1s（已入库/已在库文案可见）后自动关」（functional-spec.md:20；frontend-components.md:45），文案区分与展示窗口兼得。

### 复验依据

- 评审对象：git HEAD 4cd7d73，functional-design 三产物亲读全文。
- 服务端路由亲验：CaptureServer.swift:226-233 switch (method, path) 仅 (GET, /health) 与 (POST, /capture)，default→404；鉴权先于路由（:222-224）。200 wire item 四字段（:532-538）与 functional-spec.md:34「四字段子集、popup 只用 outcome」一致。
- 契约亲读：contract-summary.md:95-124（C4 全文）——/health 仅 get；payload text 字段含 body/title/favicon；超时 5s/2s（M5）。
- u3 暂存亲验：MultipartParser.swift:7-13（body/title/favicon 均 String?，BR3.10 只暂存不消费），与 u7 侧 base64 字符串形态兼容；CaptureService.swift:52 submit 现签名无扩展字段，C2 增补已在契约接缝显式声明（owner=u2 名义、本 Bolt 顺带），流程合规。
- 全文机械扫描：POST /health 仅剩 frontend-components.md:49 一处；suggestedType 两处均为「不发送」；2s 口径无残留 5s 客户端表述。
- 只读边界合规：未读其它单元 construction/ 目录。
