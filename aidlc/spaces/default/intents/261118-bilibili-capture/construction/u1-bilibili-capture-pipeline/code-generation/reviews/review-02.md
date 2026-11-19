## Review

**Date:** 2026-11-18T16:37:40Z
**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | Curator/Capture/MetadataFetcher.swift:261-283（resolveRedirectURL；配合 getOnce 404-430） | BR1.2 短链解析在生产会话形态下功能失效。无 delegate 的 ephemeral URLSession（makeSessionConfiguration 同构）里，系统在单个 task 内自动跟随 302——getOnce 交回的已是最终响应（实测 200 + 最终 URL），resolveRedirectURL 的逐跳循环从未推进 currentURL；B 站视频页远超 4KB 封顶，getOnce 预检/流式抛 bodyTooLarge，catch 臂 `return currentURL` 交回的是最初的 b23.tv URL，最终地址只存在于被 throw 丢弃的 `http.url` 上（终态 200 分支同样返回 currentURL）。结果：b23 短链收录永远 `bvid(fromDirect:) == nil` → B 站分支对短链永不命中 → 回落通用 HTML——AC1.1.1/AC3.1.1（b23 与 BV 同 id 判重）、FR3.1、FR2.x 补全、BR1.2 对短链全部落空（BV/av 长链不经重定向，不受影响）。且本单元测试体系结构性无法发现：服务层用例以桩 fetcher 绕过 resolveRedirectURL，fixture 用例只测纯解码；实测确认 URLProtocol 桩形态恰是 3xx 交回调用方的唯一形态（此时该代码才工作），生产形态必坏 | 短链解析改以最终响应 URL 为事实源：getOnce/探针把 `http.url` 交回（终态分支返回 `http.url ?? currentURL`；bodyTooLarge 路径携带已达地址，如扩展 MetadataFetchError 关联值或改 result type）；并为 resolveRedirectURL 补 URLProtocol 桩用例，钉「系统自动跟随形态下最终地址仍可得」 | Resolved (reviewer) |
| R-02 | Minor | Curator/Capture/MetadataFetcher.swift:304-315（bilibiliMetadata） | 信封缺 code（或非 0 code 携 data）被映射为成功，偏离 BR2.1 字面「code==0 且 data.title 非空 → 映射；其余一切失败 → 回落」：实现只判 `code == -404` 后直接 guard data/bvid/title，`{"data":{…}}`（无 code）或 `{"code":62002,"data":{…}}` 会走成功分支。真实 API 恒带 code，实际风险小，但契约语义被放宽 | guard 增加 `envelope.code == 0`（缺 code/非 0 一律 nil 回落），并补对应 fixture 用例 | Resolved (reviewer) |
| R-03 | Minor | Curator/Capture/MetadataFetcher.swift:266（resolveRedirectURL 内直呼 getOnce） | NFR-S1 字面「短链解析/元数据/未来任何补充必须经 MetadataFetcher.get() 唯一收口」未落实：短链解析以「get() 失败时交不出已跳到哪」为由（code-summary 决策 1）直呼下层原语 getOnce。意图层（GET-only/超时/封顶/≤5 跳常量）仍被 getOnce 罩住，但字面偏离未回写 NFR/契约文本 | 修 Major 时一并收口（探针仍经唯一出网闸门并交回最终 URL），或回 NFR-S1 把措辞改为「经 getOnce 唯一物理出网闸门」，二者取一 | Resolved (reviewer) |
| R-04 | Major | CuratorTests/MetadataFetcherBilibiliTests.swift:252-269（BilibiliShortLinkResolutionTests 形态一用例；同根声称失真：nfr-requirements/security-requirements.md:8 验证行、code-generation/unit-test-instructions.md:28） | 「双形态桩用例」的形态一未钉住其声称的形态：实测（本轮探针 A 复刻 makeFetcher(manualRedirect:false) 构造）URLProtocol 桩 + 无 delegate 会话下 302 由桩返回时系统不自动跟跳——回调直接收到 302、物理请求仅 1 条（上轮探针同结论）；故形态一实际与形态二同走手动逐跳路径，「终态取 http.url（≠发起 URL）」这一修复关键分支（生产形态）仍零测试覆盖。回归对照：若把 `return http.url ?? currentURL` 回退成 `return currentURL`，两用例照样绿（手动路径下两者相等），生产短链收录整链失效且发布门全绿——上轮 Major 中「测试结构性测不出」的痛点原样残留；seenPaths 断言（两形态各恰 4 条）对两种底层行为无鉴别力 | 形态一改用「伪造终态」桩：对 /xyz789 直接返回 `HTTPURLResponse(url: videoPage, statusCode: 200, …)` + 8KB 正文（模拟系统已在单 task 内跟完交回终态，response.url ≠ 发起 URL），断言 seenPaths 恰 3 条（无第二条物理 GET）且 canonical 正确——这才能真正区分「取 http.url」与「取 currentURL」；同步把 NFR-S1 验证行与 unit-test-instructions 的「生产自动跟跳（系统内跳 302）」声称改为与桩实际行为一致 | New |
| R-05 | Minor | construction/u1-bilibili-capture-pipeline/code-generation/code-summary.md:24（关键决策 1） | 决策 1 仍是修复前旧描述（「用同一对 getOnce/redirectTarget 同 ≤5 跳口径自绕环，bodyTooLarge 即返 currentURL」），与同文档「对抗评审修复」小节及实际实现（直接 session.bytes、不经 getOnce、bodyTooLarge 概念已消灭）自相矛盾，误导后续维护 | 决策 1 改写为修复后口径，或标注「已被对抗评审修复小节取代」 | New |

> R-01 Reviewer note: 功能面真修复：`resolveRedirectURL` 重写为 session.bytes 小封顶 GET + 终态地址一律取 `http.url` + 手动 3xx 兜底 + 4KB break 非错误——真实网络栈探针直证生产自动跟跳形态下新逻辑返回最终地址、旧逻辑（return currentURL）返回原始 b23 形态地址，修复的关键正是终态取 http.url。但 required_action 后半「补 URLProtocol 桩用例钉『系统自动跟随形态下最终地址仍可得』」未兑现：桩形态实测系统不自动跟跳，双形态用例实际同走手动路径，遗留 New finding N-01（Major）

> R-02 Reviewer note: guard 前置 `envelope.code == 0`（Curator/Capture/MetadataFetcher.swift:313-318），缺 code/非 0 带 data 一律 nil 回落；fixture 的 code 参数改 `Int?`，缺字段形态用例入 testOtherNonZeroCodeReturnsNilForGenericFallback（62002/-400/nil 三断言）。亲读代码与用例确认

> R-03 Reviewer note: 选措辞修路线（required_action 二选一，合规）：security-requirements.md NFR-S1 修订为「GET 原语族（get()/getOnce()/resolveRedirectURL 同一审计面）」并附修订缘由；functional-spec.md W1 BR1.2 行同步「双形态一律取响应对象上的最终地址」；代码注释（MetadataFetcher.swift:217）一致；rules.md BR1.2 原措辞（既有重定向口径）无冲突

### Validation Tool Results

| Tool | Result | Interpretation |
|---|---|---|
| 探针 A（URLProtocol 桩形态，/tmp/bili-r2/probe-form1.swift，复刻测试 makeFetcher(manualRedirect:false) 的 session 构造与 302 桩链） | 回调直接收到 302+Location，http.url=b23 发起地址，物理请求仅 1 条（/xyz789） | 桩形态系统不自动跟跳——形态一用例实际走手动逐跳路径，与形态二同路径（N-01 直接证据；与上轮独立探针互证） |
| 探针 B（真实网络栈：本机 HTTP 服务 302→8KB 页，生产 session 构造，完整复刻修复版 resolveRedirectURL 并做新旧对照，/tmp/bili-r2/probe-auto.swift） | 回调 status=200、http.url=最终地址、consumed=4096；新逻辑返回最终地址（NEW-CORRECT=true）；旧逻辑 return currentURL 返回原始地址（OLD-CORRECT=false）；服务器日志 4×/source 后各紧跟 /video/BV…（单 task 内系统跟跳） | R-01 功能修复在生产自动跟跳形态下真实有效；4KB break 生效；修复关键恰是终态取 http.url——N-01 严格圈定在测试鉴别力，非功能 |
| xcodegen generate + xcodebuild build -project Curator.xcodeproj -scheme Curator -destination 'platform=macOS' | EXIT=0，BUILD SUCCEEDED | 编译验证线亲验通过，与 code-summary 自述一致 |
| git status/diff 核对（基线 d61cc06，与上轮同一工作树未提交改动） | 实际触碰=manifest 10 文件（6 改+4 新）逐一吻合；URLNormalizer 零触碰；服务层 diff（canonicalReroute/faviconHost/显式优先合并）与上轮核对结论一致 | manifest 边界与 BR0.1 存量不可变边界未被触碰；修复未破坏既有面 |
| record 措辞静态核对 | NFR-S1（GET 原语族+修订缘由）、functional-spec W1 BR1.2 行（双形态取响应对象最终地址）、rules.md BR1.2（既有重定向口径，无冲突）、C1 键序（encode/knownOrder/decode 三处）、BR3.1 二段判重与 canonical 派生、AgentManual 增补 | R-03 三处同步成立；上轮已核对过的契约面（C1/C2/C3、BR2.2、pic 升 https、favicon 口径）复查无回归 |

### Summary

评审对象 = 工作树未提交改动（基线 d61cc06，同上轮）。对抗核对：R-01 功能面真修复——resolveRedirectURL 重写后经真实网络栈探针直证生产自动跟跳形态下返回最终地址（旧逻辑对照返回原始 b23 地址），4KB break 生效；R-02 guard 前置与缺 code 用例落实；R-03 措辞修路线三处同步。阻断项一条新 Major（N-01）：补盲区测试声称钉「双形态」但形态一在桩下实测不自动跟跳（两轮独立探针互证），两用例同走手动路径，「终态取 http.url」关键分支零回归保护——回退该行测试仍全绿，上轮「测试结构性测不出」痛点原样残留；修法轻（伪造终态 response.url 的桩 + 同步三处声称文本）。另一条 Minor：code-summary 关键决策 1 仍是修复前旧描述，同文档自相矛盾。测试按仓库铁律未执行，不构成 finding。修 N-01（含声称文本同步）后可再议 READY。
