# 倡议简报 — Curator 统一资料库

> 汇编自 Ideation 全部产物：[意图声明](../intent-capture/intent-statement.md)、[干系人地图](../intent-capture/stakeholder-map.md)、[竞争分析](../market-research/competitive-analysis.md)、[市场趋势](../market-research/market-trends.md)、[自建vs购买](../market-research/build-vs-buy.md)、[可行性评估](../feasibility/feasibility-assessment.md)、[约束登记表](../feasibility/constraint-register.md)、[RAID](../feasibility/raid-log.md)、[范围文档](../scope-definition/scope-document.md)、[意图 Backlog](../scope-definition/intent-backlog.md)、[线框图](../rough-mockups/wireframes.md)、[用户流程](../rough-mockups/user-flow.md)。

## 意图与问题

技术栈、产品、设计图（后扩展至含技术文章、视频链接共五类）散落在书签、笔记、文件夹各处，Curator 要成为承载五类内容的统一本地资料库。成功标准：新素材分钟级收录、之后找得到。触发：新项目技术选型与设计参考整理的具体场景。

## 市场验证摘要

无单一现成工具覆盖「五类统一 + 状态/审阅流程 + 本地优先」；用户已试过现成工具不满意（自建结论详见 [build-vs-buy](../market-research/build-vs-buy.md)）。MCP 成为 agent 工具接入事实标准，支撑下一版 agent 接口方向。

## 可行性与风险要点

技术可行、无阻塞项。两大工程量：数据层重构+迁移、Chromium 扩展（不阻塞核心收录）。四条已确认风险及缓解：范围膨胀（MoSCoW 已排）、扩展工程量（兜底入口）、迁移保真（脚本+校验）、体验稀释（设计遵循 DESIGN.md 演进）。

## 范围边界

- **内（Must）**：五类收录与浏览、快速收录（快捷键面板/拖拽/分享菜单）、Chromium 扩展（后置交付）、搜索筛选、标签、既有收藏迁移（发布前必须完成）；Should：收件箱适配五类；Could：热度元数据
- **外**：iOS/多端、云同步、协作分享、类型间关联、agent 接口（下一版方向）、视频分析、文章深度分析
- 验收底线：五类都能收、能看、能搜（即使粗糙）

## 概念设计

侧栏按五类分区（设计图区瀑布流、图片即卡片）；技术栈详情以组合清单为主；三收录入口汇聚类 Spotlight 快速收录面板；设计语言在 DESIGN.md v4 上演进（类型图标/类型色/图片卡变体）。已知遗留：扩展 UI 概念延后到精稿/需求阶段（用户已确认）。

## 团队与节奏

单人项目（无外部相关方），实现由 AI 代理承担、用户决策；稳步数周节奏、无硬性日期。

## Go/No-Go 建议

**Go。** 范围已收敛、风险有缓解、地基（Curator v0.1）可用、成功标准可验收。建议按价值优先次序进入 Inception：先逆向工程摸清现有代码，再需求与设计。

## Assumptions & Open Questions

- [assumption] 文章形态（纯链接 vs 摘要+链接）、扩展 UI 概念、类型色方案为 Inception 待定项。
- [assumption] 报告文件解析管线保留（服务产品类既有来源）。
