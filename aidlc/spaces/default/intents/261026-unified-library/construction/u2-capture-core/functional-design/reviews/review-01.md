## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-28T07:57:25Z
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/rules.md > BR2.5（对照 BR2.3）与 entities.md > source-of-truth > MetadataFetcher.fetch | 抓取超时口径自相矛盾并违背已确认决策：BR2.5 与 entities 写「恰两个原始 GET（HTML+favicon），各 2s 超时」，两个 GET 串行最坏可等约 4s；而 BR2.3 的窗口条件是「2s 内抓取成功」（针对整个 fetch 步骤），功能设计问答 Q2=A 明确「Enter 后最多等 2s、收录永不超 2s 等待」。1s-4s 区间算成功还是降级、favicon 是否还发，三处口径不一致，开发者只能自行猜 | 把 2s 定义为覆盖两个 GET 的 fetch 步骤总预算（favicon 只用剩余预算，预算耗尽即跳过 favicon、按已有结果正常入库），并同步修订 BR2.3、BR2.5 与 entities 中 MetadataFetcher 的「各 2s 超时」表述，使三处一致 | New |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/functional-spec.md > W1 步骤 2/3/6（对照 entities.md > CaptureDraft.item、rules.md > BR2.2/BR2.6） | 判重所用的 canonicalKey 推导路径不可直接实现：步骤 2 写「U1 侧完成，本单元传值」，但步骤 3 又以 canonicalKey 直接调 C1 find，而 C1 契约未暴露任何 key 推导函数、U1 的 W1 也要求调用方计算 key，归属表述自相矛盾。更关键的是 source=imageData 的草稿 title 在全部工件中从未定义，而 entities 约束 key「复用 U1 BR1.2 合成语义」（类型前缀 + title 规范化）——不同图片同名或无标题时合成 key 相同，第二次拖拽会被判为 existing 静默丢弃；且 BR2.2 触发范围明确排除 imageData，BR2.6 却让 imageData「同样先 find」，两规则对 imageData 是否判重互相矛盾 | 写明 key 由本单元按 U1 BR1.2 语义计算（修正「U1 侧完成」表述）；定义 source=imageData 草稿的 title 来源，并规定其 canonicalKey 掺入 imageFileRef 或内容散列等唯一成分，保证不同图片不判重；统一 BR2.2 与 BR2.6 对 imageData 的口径 | New |
| R-03 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/functional-spec.md > W1 步骤 7 | 步骤 7 把 upsert 结果无条件映射为 .created，但 C1 契约里 upsert 同 key 返回 existing 且不抛错；fetch 为 async 挂起，同一 URL 快速双提交（或与迁移写入并发）时，第二个 submit 的 find 未命中、upsert 却可能返回 existing，此时 submit 返回什么未定义 | 写明 upsert 返回 existing 时 submit 映射为 .existing(既有条目) | New |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/functional-spec.md > 错误与降级矩阵 | 矩阵未覆盖 W1 步骤 4 中 favicon 经 C3 挂点落盘失败的情形；若沿用 BR2.7「挂点报错上抛」的模式处理，一次本已成功的 URL 收录会被 favicon 写盘失败整体阻断，与 NFR5「任一降级路径不阻断收录」相悖 | 在矩阵中补一行：favicon 挂点失败按降级处理（条目照常入库、无图标），不上抛 | New |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/functional-spec.md > 派生视图 > 实体关系 | 该 ER 图自称派生自 entities YAML，但三处不符：CaptureDraft→LibraryItem 画作 0..1（YAML 为 1→1）；CaptureService→CaptureOutcome 用单字符 o 基数（YAML 为 1→1）；CaptureService→RefetchResult 这条边在 entities 的 relationships 中不存在 | 按 entities YAML 重新生成 ER 图：修正两处基数；RefetchResult 关系要么补进 YAML、要么从图中移除 | New |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/entities.md > CaptureOutcome（对照 inception/contract-design/contract-summary.md > C2） | U2 实体与规则把降级标记命名为 metadataDegraded，C2 契约摘要中的字段名是 degradedMetadata，两者字母顺序互换；作为 C2 owner 落契约同步说明时若不同名，消费方（u3/u4）会拿到两个名字 | 定稿单一命名（沿用 C2 的 degradedMetadata 或明确修订契约文本），全文统一 | New |
| R-07 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/rules.md > BR2.1 | BR2.1 的 ELSE 分支把未携带 suggestedType 的 source=name 直接缺省为 techStack，而组件目录 CaptureService 行为写「纯文本→需显式类型」；分享菜单提交纯文本（不带 suggestedType）时会静默建成技术栈条目 | 在 BR2.1 注明该缺省仅为调用方未传 suggestedType 时的兜底并与组件目录行为对齐，或将无类型的 name 提交改为要求显式类型 | New |
| R-08 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/entities.md > FetchedMetadata.faviconData（对照 rules.md > BR2.5） | 「U3 就绪前 favicon 仅随 FetchedMetadata 返回内存（面板即时预览）」无法兑现：submit 的返回只有 CaptureOutcome，不含任何图标数据，内存中的 favicon 没有任何经 C2 到面板的通道 | 删去「面板即时预览」的承诺，或注明 U3 就绪前 favicon 只存在于抓取结果内部、不进任何界面 | New |
| R-09 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/rules.md > BR2.1（对照 entities.md > MetadataFetcher.fetch 约束） | 类型识别链没有组件目录 CaptureService 行为中的「图片 URL→设计图」分支，也未记录偏差：图片 URL 将一律识别为 article（且 designImage 经 URL 落库所需的 imageFileRef 路径完全未涉及） | 补上图片 URL 识别分支（同一 HTML GET 返回的图片字节经 C3 挂点落盘取得 imageFileRef），或在规则中显式记录不做的决策与理由 | New |
| R-10 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/entities.md > MetadataFetcher.fetch 约束 | 解析范围限定 og:title/og:site_name，无 HTML title 兜底；大量缺少 og: 标签的站点将全部走降级裸链接，AC1.2.1「自动带标题」的命中率会明显受损（问答 Q3 文本即如此措辞，若为有意为之请显式确认） | 明确 og:title 缺失时是否回退 HTML title（建议回退），写入 BR2.3 或 MetadataFetcher 约束 | New |

### Summary

前稿七项缺陷均已在当前工件中核实修复（find 只读判重 + upsert 恰一次、name 来源判重、favicon 经 C3 挂点、13 条 AC 全数追踪、无虚构 C1 动词、YAML 事实源与 BR2.1-BR2.7、metadataDegraded 的 C1 增补请求与兜底），架构骨架成立；剩余问题集中在两处需澄清的口径——2s 应为总预算而非各请求超时、imageData 草稿的 title 与 canonicalKey 推导未定义——均为局部可修（0 Critical、2 Major），按裁决规则判 READY。
