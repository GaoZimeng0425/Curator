# Bolt 计划 — Curator 统一资料库

> 输入：全部 Inception 工件——[需求](../requirements-analysis/requirements.md)（验收底线与 NFR 预算）、[用户故事](../user-stories/stories.md)、[精稿](../refined-mockups/mockups.md)、[组件目录](../domain-design/components.md)（组件→单元映射）、[单元工件](../units-generation/unit-of-work.md)、[契约](../contract-design/contract-summary.md)、[团队实践](../practices-discovery/team-practices.md)+ 本阶段问答（一单元一 Bolt）。**Bolt = 一次贯穿施工阶段的构建交付批次，结束于"能运行的东西"**；本计划一单元一 Bolt（7 个），单人串行、每单元完成检查点（Construction Iteration: unit-major，实践已确认薄切片 ON）。排序 = 薄切片先行 + 价值优先（依据见 [risk-and-sequencing-rationale](risk-and-sequencing-rationale.md)）。

## Bolt 序列表

| # | Bolt | Unit（目录） | 走廊骨架？ | Definition of Done | 信心假设（交付后我们能知道什么） | 预期演示 |
|---|---|---|---|---|---|---|
| B1 | 数据核心薄片 | U1 u1-library-core | ✅ 走廊骨架（walking skeleton：能从头到尾跑通的最小版本，先证明各部分连得上） | 五类模型/单容器双 store/判重/查询/搜索预计算全绿（TDD）；**最小五类画廊薄 UI 可运行**：内置调试入口写入五类各一条 → 简易网格展示 → 搜索命中；既有 URLNormalizer 契约用例保持绿 | 五类在同一 SwiftData 容器上 收→存→显→搜 端到端成立；canonicalKey 判重可靠——整个数据底座风险（RAID R3 前半）被证伪 | 运行 app，调试写入五类样例，网格出现五类条目，搜索「Swift」命中技术栈条目 |
| B2 | 收录编排 | U2 u2-capture-core | — | 类型识别规则/判重/编排全绿；元数据抓取成功与降级路径均有测试（网络 mock） | 面板路径的收录逻辑（识别/判重/降级）可脱离 UI 正确工作 | 测试演示：URL→类型识别表；断网场景收录为裸链接 |
| B3 | 收录通道 | U3 u3-capture-channels | — | ImageStore 原子写+缩略图；CaptureServer 本地 HTTP（token 鉴权）+ /health；ShareExtension target 提交链路通 | 进程外提交链路（HTTP/分享）与图片落盘纪律（NFR4）成立 | curl 携 token POST /capture 落库；拖图入窗直收；分享菜单收录一条 |
| B4 | v5 画廊 | U4 u4-gallery-ui | — | 五类分区/卡片/TypeBadge/详情（产品/技术栈/文章/视频）/通用标注/三态/FilterBar/排序/收录面板（含技术栈变体）按 DESIGN.md v5 验收；**收件箱模式移除完成且退役清单记录** | 每天都会用的浏览体验可用；「随收随得」成功标准在 UI 侧达成；收件箱移除无残留 | 全键盘走查五类浏览/搜索/打标；面板收录一条技术栈（组合+用途） |
| B5 | 设计图瀑布流 | U5 u5-design-gallery | — | 瀑布流/渐进加载/大图浮层/多选批标可用；千条缩略图滚动达 60fps 目标；缺图占位不阻断 | 图片型内容的浏览体验与性能预算（NFR3）成立 | 100+ 张图滚动流畅；点开大图 ←→ 切换；多选打标签 |
| B6 | 迁移与退役 | U6 u6-migration | — | 真实旧数据迁移 0 丢失（数量/状态分布 100% 比对）；差异清单+重试可用；报告通道退役（监听/设置移除）；原始 md 未动 | 最大的数据风险（RAID R3）被真实数据证伪；发布门槛（迁移 Must）达成 | 用本机真实三本手册跑迁移，校验报告全绿，画廊见全部旧收藏 |
| B7 | 浏览器扩展 | U7 u7-browser-extension | — | Chrome/Edge 装载扩展：popup 识别+一键收录；文章正文随收录入库；未运行失败态+重试 | Must 项最后一块拼图：最高效收录入口成立（范围 Q2 升 Must 的理由兑现） | 浏览器中一键收录当前页；文章页收录后库内可读正文；Curator 关闭时失败态 |

## 施工节奏（已确认的设置）

- Construction Iteration: **unit-major**（一单元跑完其全部适用阶段再下一个）+ Construction Checkpoints: **enabled**（每单元完成有人工检查点）+ serial 执行。
- 每单元施工阶段（按 kind 裁剪）：功能设计 → NFR 需求 → NFR 设计 → 基础设施设计 → 代码生成（Plan Approval 首次必停）→ 构建与测试（收尾一次）→ CI 流水线（收尾一次）。
- 质量门槛：每 Bolt 合并前本地全量测试 + 覆盖率报告（80% 目标，TDD）。
