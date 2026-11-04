## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-28T09:29:27Z
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/nfr-requirements/tech-stack-decisions.md > 决策表 T6 | T6 声称「Pulse 已在 U1 引入并沿用其记录器协议」。经查 U1 的技术栈决策（u1-library-core 同阶段 tech-stack-decisions.md T6）明确「零新增」第三方依赖，全文无 Pulse；CodeKB technology-stack 也记录 Kingfisher 为仓库唯一第三方依赖。本单元引用了一个不存在的依赖与不存在的记录器协议；照此实现时开发者要么找不到可沿用的协议，要么实际新增 Pulse 依赖、反而与本文件「零新增依赖」的标题口径自相矛盾 | 将 T6 改为与事实一致：U1 并未引入 Pulse，记录器改为本单元自定义的最小注入式记录协议（沿用功能设计的「记录器协议留痕」语义即可）；如确需引入 Pulse，作为显式新增依赖决策单独记录并给出追溯，不得表述为「已在 U1 引入」 | Resolved (reviewer) |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/nfr-requirements/security-requirements.md > 认证与授权 | 「本单元是**全应用唯一出网点**……MetadataFetcher 的 GET 请求即 NFR7 豁免面的全部内容」与 NFR7 原文矛盾：requirements.md NFR7 的豁免面除「收录时的元数据抓取（FR2.4）」外还明确包含「既有头像拉取」（Kingfisher 头像加载，U3/U4 侧使用，CodeKB 有载）。安全需求文档据此错误描述了全应用的网络出网面 | 改写为「U2 内唯一出网点是 MetadataFetcher 的两个 GET」，并注明 NFR7 豁免面另含 U3/U4 的既有头像拉取；删除「全应用唯一出网点」与「NFR7 豁免面的全部内容」的全称表述 | Resolved (reviewer) |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/nfr-requirements/security-requirements.md > 网络面威胁考量 > 大响应 | 8MB 体积上限只覆盖 HTML GET；favicon GET 的响应无任何体积上限，而按 BR2.5 favicon 字节会整块进入内存（U3 就绪前随 FetchedMetadata 返回内存）。用户收录一个恶意页面时，站点可返回超大 favicon 绕过本文档自己的 DoS 收敛逻辑（2s 超时是时间界不是字节界），造成内存膨胀甚至 OOM，进而违反 NFR5「降级不阻断主流程」。且 tech-stack-decisions T1 的「8MB 响应上限」紧跟两个 GET 表述、读作覆盖两者，与本文件的 HTML-only 口径不一致 | 明确「两个 GET 的响应均设体积上限」（HTML 8MB、favicon 给出更小上限，或统一上限），并统一 security-requirements 与 tech-stack-decisions T1 两处表述 | Resolved (reviewer) |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/nfr-requirements/security-requirements.md > 数据保护 > NFR7.4 行 | NFR7.4 的追溯列写「security-requirements（u1）输入校验原则延续」，指向兄弟单元工件而非可追溯的上游 ID；行内缺少父级 NFR7 锚点（traceability.json 中 NFR7 已含 NFR7.4，但行内追溯不自洽） | 追溯列补 NFR7（父级锚点，可加 FR2.4），兄弟单元的原则引用改为说明性备注而非追溯目标 | Resolved (reviewer) |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/nfr-requirements/tech-stack-decisions.md > 性能预算 | 「各 2s 超时」未钉死超时语义：系统 URLSession 的请求超时按数据到达重置（idle 语义），慢速滴流响应可使单个 GET 远超 2s，从而使本表「最坏 ≈4s」的上界失效——这正是本阶段 Q1=B 定稿要钉住的预算 | 在性能预算中注明每个 GET 的 2s 为整体硬 deadline（含重定向链，资源级超时语义），保证串行最坏 ≈4s 成立，并与 T5 的 mock session 超时断言口径对齐 | Unresolved |

> R-01 Reviewer note: 技术栈决策 T6 溯源已改指 u1 nfr-design 阶段 Q2 决策与 project.yml，并注明 u1 nfr-requirements T6「零新增」系该阶段时点的正确记录、已被 nfr-design 更新；抽查确认 u1 security-design 确为「引入 Pulse」的正式记录，project.yml 已落 Pulse 包（注释同引 Q2 决策）——溯源链完整闭合

> R-02 Reviewer note: 认证与授权节已收窄为「U2 侧唯一出网点」，并补记头像拉取（Kingfisher）豁免归 U3/U4 侧非本单元、C4 token 与本单元无关——与 NFR7 豁免面两条（FR2.4 元数据抓取 + 既有头像拉取）逐项对应，不再以全系统全称口径替他单元背书

> R-03 Reviewer note: favicon 字节上限已补齐且四处一致：security-requirements NFR7.3 行、网络面「大响应」条、tech-stack-decisions T1 与性能预算表均为 HTML 8MB / favicon 1MB 双封顶，超限按失败降级、不整块载入内存

> R-04 Reviewer note: NFR7.4 追溯列已含 NFR7 父锚（「NFR7（u1 security-requirements 输入校验原则延续）」）

> R-05 Reviewer note: 修复方向反了：NFR7.3、T1 与性能预算表三处新增「滴流响应同样被截断——保证 fetch 步骤 ≈4s 上界成立」，但 Apple 文档对 timeoutIntervalForRequest 的明确语义是「计时器每当有新数据到达即重置」（空闲计时器）——服务器每 <2s 滴一个字节即可无限续命单个 GET，字节封顶只限容量不限时长，≈4s 硬上界仍无机制支撑；应改用 timeoutIntervalForResource 或任务级 wall-clock deadline 兜底（降级路径存在、单用户本地语境，维持 Minor）

### Summary

四项修复到位：Pulse 溯源指向 u1 nfr-design Q2 决策与 project.yml、出网点收窄为 U2 侧并补记头像豁免归属、HTML 8MB / favicon 1MB 双封顶四处一致、NFR7.4 补回 NFR7 父锚。唯一遗留 R-05（Minor）：工件断言 timeoutIntervalForRequest 能截断滴流响应并「保证 ≈4s 上界」，与官方「数据到达即重置计时器」语义相悖，硬上界需 resource 级超时或任务级 deadline 兜底；仅一条 Minor 开放，不阻塞 READY。
