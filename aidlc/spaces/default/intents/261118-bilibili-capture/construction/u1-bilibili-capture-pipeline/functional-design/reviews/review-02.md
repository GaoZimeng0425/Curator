## Review

**Date:** 2026-11-18T15:02:26Z
**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | construction/u1-bilibili-capture-pipeline/functional-design/rules.md:57(BR3.1 action);functional-spec.md:22(W1 落盘行) | 新建条目的 id 派生口径缺失:AC1.1.1/AC3.1.1(stories Given 明写"经 b23 收录,canonical id")要求条目 id 由 canonical 派生,但 BR3.1 仅在判重查询侧写"canonical 重派生 id 再查",落盘侧只规定 item.url=canonicalURL,对两段皆未命中时新建条目的 id 取值只字未提;实码现状是 id 在 fetch 前由原始 URL 派生(WikiCaptureService.swift:43),若实现照 W1 仅改 url,则经 b23 收录的条目 id 为 b23 派生,后续 BV 长链收录两段判重皆查不到该条目,重复成条,AC3.1.1 判重闭环断裂 | BR3.1 action 与 W1 落盘行补明:两段皆未命中且 canonical 存在时,新建条目 id 采用 canonical 派生 id(canonical 缺席时沿用原始派生 id) | Resolved (reviewer) |
| R-02 | Major | construction/u1-bilibili-capture-pipeline/functional-design/rules.md:38(BR2.1 trigger)与 rules.md:27-34(BR1.3) | trigger 环状矛盾且调用次数歧义:BR2.1 trigger="BR1.3 得到 canonicalURL",而 BR1.3 的 av 路径 canonicalURL 需"经 BR2.1 响应回填"(W1 第 16 行亦自认),av 形态按字面 BR2.1 永不触发;且 av 以 ?aid= 请求与元数据请求是否为同一次调用未在规则层说明(C3 仅契约注释带过),1 次还是 2 次出网直接影响行为与 NFR 口径 | BR2.1 trigger 改为"BR1.1/BR1.2 识别命中得 VideoRef(bvid 或 aid 形态)",并注明 av 以 ?aid= 单次调用同时回填 bvid 与取元数据(或明确两次调用的边界) | Resolved (reviewer) |
| R-03 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/rules.md:45-51(BR2.2)、rules.md:62-68(BR6.1) | 规则六要素缺 Exception(BR0.1 已示范显式写"无",这两条遗漏),违反 functional-design-guide 规格格式与阶段评审点 | BR2.2 补 exception(如"payload 无显式字段时全部采用接口结果");BR6.1 补"无" | Resolved (reviewer) |
| R-04 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/rules.md:40(BR2.1 action)与 entities.md:32-40(FetchedMetadata) | 措辞矛盾:BR2.1 称 description(折 500)与其他字段一起"映射进 FetchedMetadata 扩展字段",但 entities 与 functional-spec.md:43 实体视图定义扩展字段为 4 个(canonicalURL/coverURL/durationSeconds/ownerName),description 属既有字段 | BR2.1 措辞改为"description 写入既有 description 字段(同 og:description 口径折 500)",扩展字段保持 4 个 | Resolved (reviewer) |
| R-05 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/functional-spec.md:9-37(W1/W2)、entities.md | B 站 API 分支成功路径的 site/siteName 与 favicon 行为未定义:实码通用路径有 siteName→site 与 favicon 独立降级(MetadataFetcher.swift:202-212),B 站分支命中时是否补抓 favicon、siteName 取何值(site 若随原始 URL 取 b23.tv 则与 canonical url 不符)无一行覆盖,W2 矩阵亦无该行,code-gen 只能自行猜测 | 在 W1/W2 明确:B 站分支成功时 site 取值口径(建议 canonical 的 host),以及 favicon 补抓(经既有独立降级)或明确不抓 | Resolved (reviewer) |
| R-06 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/traceability.json:12(FR2.3)、:22(NFR2) | coverage OK 行的 target 未按阶段口径命名 BRx.y:FR2.3 target 为"WikiItem(author/duration/durationLabel)",NFR2 target 为"W2 降级矩阵",均非 rules.md 中可校验的 BR ID(traceability 传感器按 BRx.y 核对) | FR2.3 target 改为"BR2.1, BR3.1";NFR2 target 补 BR 引用(如"BR1.2, BR1.3, BR2.1, W2") | Resolved (reviewer) |
| R-07 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/rules.md:56(BR3.1 condition);entities.md:13(BilibiliVideoRef.bvid) | 可判定性瑕疵:BR3.1 condition"canonicalURL 非且≠原始 URL"笔误缺"nil";entities 的 bvid validation"av 形态存 aid"与契约 C2"bvid(fromDirect:) 对 av 号返回 av+数字 形态"的存放口径含糊(av 形态下 bvid 字段取值未定,直接照函数返回填充会违反自身 BV+10 位 validation) | 笔误补全为"非 nil 且≠原始 URL";entities 注明 av 形态下 bvid=nil、aid 持 av 号,并说明 C2 函数返回串如何进字段 | Unresolved |
| R-08 | Minor | construction/u1-bilibili-capture-pipeline/functional-design/functional-spec.md:41-45(实体-关系视图) | 阶段定义要求 functional-spec 携带派生 ER 图为 mermaid 图,实际为 ASCII 文本框 | 将实体-关系视图改为 mermaid(erDiagram 或 graph),内容不变 | Resolved (reviewer) |
| R-09 | P3 | rules.md BR2.1 | 「site=url.host(bilibili.com)」的 url 指代未钉死:m.bilibili.com/b23 形态下与括号标注可能不符;favicon 站点根同歧义 | 落码时钉死为 canonical 的 host(bilibili.com),favicon 从该 host 取 | New |
| R-10 | P3 | rules.md BR1.2 | 短链解析出网未点名经 get() 收口,NFR1 target 只点名 BR2.1 | BR1.2 补「经 get() 收口」措辞,NFR1 target 补 BR1.2 | New |

> R-01 Reviewer note: BR3.1 action 与 W1 落盘行已钉「新建条目 id/canonicalKey 一律由 canonicalURL 派生」并带 canonical 缺席 exception,与 WikiItem.swift:76-82 机制核对一致

> R-02 Reviewer note: BR2.1 trigger 改直链形态(键=bvid 或 aid),单次 GET 兼回填权威 bvid(出网=1,短链另+1);BR1.3 改「BR2.1 成功返回」以响应 bvid 为准,环消除

> R-03 Reviewer note: BR2.2/BR6.1 缺 Exception:两条均已补

> R-04 Reviewer note: BR2.1 措辞改为 description 写既有字段,扩展字段保持 4 个,口径矛盾消除

> R-05 Reviewer note: BR2.1 action 已定义 site=url.host(bilibili.com) 与 favicon 沿既有独立降级

> R-06 Reviewer note: FR2.3/NFR2 target 已补 BR 引用

> R-07 Reviewer note: 笔误已修,但 entities 的 BilibiliVideoRef 在 av 形态下 bvid/aid 字段归属与 C2 函数返回如何进字段仍含糊;影响仅编排期值构造,降为 P3 不阻塞

> R-08 Reviewer note: ER 视图已改 mermaid erDiagram+文本回退
