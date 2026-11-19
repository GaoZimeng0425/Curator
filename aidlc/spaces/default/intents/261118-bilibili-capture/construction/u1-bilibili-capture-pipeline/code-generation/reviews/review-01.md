## Review

**Date:** 2026-11-18T16:14:36Z
**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | Curator/Capture/MetadataFetcher.swift:261-283（resolveRedirectURL；配合 getOnce 404-430） | BR1.2 短链解析在生产会话形态下功能失效。无 delegate 的 ephemeral URLSession（makeSessionConfiguration 同构）里，系统在单个 task 内自动跟随 302——getOnce 交回的已是最终响应（实测 200 + 最终 URL），resolveRedirectURL 的逐跳循环从未推进 currentURL；B 站视频页远超 4KB 封顶，getOnce 预检/流式抛 bodyTooLarge，catch 臂 `return currentURL` 交回的是最初的 b23.tv URL，最终地址只存在于被 throw 丢弃的 `http.url` 上（终态 200 分支同样返回 currentURL）。结果：b23 短链收录永远 `bvid(fromDirect:) == nil` → B 站分支对短链永不命中 → 回落通用 HTML——AC1.1.1/AC3.1.1（b23 与 BV 同 id 判重）、FR3.1、FR2.x 补全、BR1.2 对短链全部落空（BV/av 长链不经重定向，不受影响）。且本单元测试体系结构性无法发现：服务层用例以桩 fetcher 绕过 resolveRedirectURL，fixture 用例只测纯解码；实测确认 URLProtocol 桩形态恰是 3xx 交回调用方的唯一形态（此时该代码才工作），生产形态必坏 | 短链解析改以最终响应 URL 为事实源：getOnce/探针把 `http.url` 交回（终态分支返回 `http.url ?? currentURL`；bodyTooLarge 路径携带已达地址，如扩展 MetadataFetchError 关联值或改 result type）；并为 resolveRedirectURL 补 URLProtocol 桩用例，钉「系统自动跟随形态下最终地址仍可得」 | New |
| R-02 | Minor | Curator/Capture/MetadataFetcher.swift:304-315（bilibiliMetadata） | 信封缺 code（或非 0 code 携 data）被映射为成功，偏离 BR2.1 字面「code==0 且 data.title 非空 → 映射；其余一切失败 → 回落」：实现只判 `code == -404` 后直接 guard data/bvid/title，`{"data":{…}}`（无 code）或 `{"code":62002,"data":{…}}` 会走成功分支。真实 API 恒带 code，实际风险小，但契约语义被放宽 | guard 增加 `envelope.code == 0`（缺 code/非 0 一律 nil 回落），并补对应 fixture 用例 | New |
| R-03 | Minor | Curator/Capture/MetadataFetcher.swift:266（resolveRedirectURL 内直呼 getOnce） | NFR-S1 字面「短链解析/元数据/未来任何补充必须经 MetadataFetcher.get() 唯一收口」未落实：短链解析以「get() 失败时交不出已跳到哪」为由（code-summary 决策 1）直呼下层原语 getOnce。意图层（GET-only/超时/封顶/≤5 跳常量）仍被 getOnce 罩住，但字面偏离未回写 NFR/契约文本 | 修 Major 时一并收口（探针仍经唯一出网闸门并交回最终 URL），或回 NFR-S1 把措辞改为「经 getOnce 唯一物理出网闸门」，二者取一 | New |

### Validation Tool Results

| Tool | Result | Interpretation |
|---|---|---|
| xcodebuild build -project Curator.xcodeproj -scheme Curator -destination 'platform=macOS' | EXIT=0（BUILD SUCCEEDED，仅多 destination 警告） | 编译验证线亲验通过；与 code-summary 自述一致 |
| URLSession 探针（URLProtocol 桩形态，/tmp/bili-probe/probe.swift） | 302+Location 由桩返回时，bytes(for:) 回调直接收到 302 本身，不自动跟随 | 桩形态 3xx 交回调用方——resolveRedirectURL 的手动逐跳仅在此形态可用（与既有 MetadataFetcherTests 重定向用例的第二次请求来自 get() 手动循环的解释吻合） |
| URLSession 探针（真实网络栈形态，本机 HTTP 服务 302→64KB 页，probe2/probe3） | 回调收到 status=200、url=/final、expectedLen=65536；单 task 内系统已自动跟随 302 | 生产形态下 getOnce 交回最终响应、currentURL 不前进、bodyTooLarge 抛出时最终地址随响应对象丢弃——Major finding 的直接实验证据 |
| git diff/status 核对 | 实际触碰 = manifest 10 文件（6 改 + 4 新）逐一吻合；URLNormalizer.swift 零 diff；pbxproj/xcscheme 为 xcodegen 再生工件（新文件已注册，Step7 预期内） | source-manifest 与实际一致；BR0.1 存量不可变边界未被触碰 |
| 契约/规则静态核对 | C2 四函数签名与三态、C1 键序 cover<author<duration<combo（encode/knownOrder/decode 三处 + 测试钉序）、C3 -404→httpStatus(404)→pageNotFound 拒收、BR3.1 二段判重与 canonical 派生、BR2.2 显式优先、pic http→https 与非 http(s)→nil、favicon host 口径对非 B 站路径逐字等价（canonicalURL=nil → `?? url.host`）、collapseAndCap 为等价抽取 | 除上列 findings 外，契约与规则落实面未发现其它缺口；29 用例（14+7+6+2）与计划 Step6 清单逐项对应，写而在场、未执行（符合仓库铁律） |

### Summary

评审对象 = 工作树未提交改动（基线 d61cc06）。计划 8 步全勾、产物齐备、manifest 与实际触碰一致，编译亲验通过；C1/C2 契约面、BR3.1/BR2.2、pic 升 https、回归面（favicon 口径/descriptionFrom 等价重构/URLNormalizer 零触碰）均核对无误。阻断项一条 Major：短链解析 resolveRedirectURL 依赖「3xx 交回调用方」的会话形态，而生产 URLSession 在单 task 内自动跟随重定向（已实验证实两种形态），导致 b23 短链收录在生产环境必然回落通用路径，本单元的核心 AC（短链判重同 id/五字段补全）对短链失效，且现有测试体系（服务层桩 + 纯解码 fixture）结构性无法发现。另有两处 Minor（信封 code 字面语义放宽、NFR-S1 收口措辞偏离）。测试按仓库铁律未执行，不构成 finding。修复 Major 并复评后可再议 READY。
