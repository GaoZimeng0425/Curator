# 竞争分析 — Curator 统一资料库

> 承接意图声明（`ideation/intent-capture/intent-statement.md`）：把 Curator 完善为技术栈/产品/设计图（经本阶段 Q7/Q9 更新后共五类，另含技术文章、视频链接）的统一资料库。本文基于用户回答（Q1-Q9）与联网调研，联网事实均附出处。

## 竞品概览

| 工具 | 定位 | 优势 | 对本需求的差距 | 定价 |
|---|---|---|---|---|
| [Eagle](https://cn.eagle.cool) | Win/Mac 设计素材管理 | 90+ 文件格式（图片/视频/音频/PSD/Sketch 等）、浏览器插件一键收藏、拖拽截图、智能标签与元数据 | 面向"文件素材"：产品/技术栈等条目型内容弱，无状态/审阅流程 | 买断制约 ¥1050 起（2 台设备，终身更新）[官网](https://cn.eagle.cool)、[小众软件](https://meta.appinn.net/t/topic/82477) |
| [Billfish](https://www.billfish.cn) | 免费素材管理 | 完全免费；资料库与文件系统直接关联无需搬运；支持导入 Eagle 素材库 | 同样面向文件素材，条目型内容与链接管理弱 | 免费 [少数派对比](https://sspai.com/post/76222)、[异次元评测](https://www.iplaysoft.com/billfish.html) |
| [Raindrop.io](https://raindrop.io) | 全能书签管理 | 链接收藏体验好；免费版无限书签/设备/标签；Pro 提供全文搜索与永久备份 | 只有链接：无图片库、无条目状态/审阅 | 免费；Pro 约 $28/年 [官方定价](https://raindrop.io/pro/buy) |
| Notion / Obsidian | 全能笔记（用户经验） | 什么都能记 | 收录动作慢、图片浏览体验弱（Q1/Q2 用户回答） | — |
| Curator（现状） | 产品/App 收藏画廊 | 三源收录、状态打标、收件箱审阅；本地单机 | 尚不承载技术栈/设计图/文章/视频链接等类型（本次工作要补） | 自有项目 |

## 基本盘能力（Table Stakes）

用户确认第一版不可缺的能力（Q4），与竞品普遍提供的对齐：

- 快速收录（拖拽/快捷键）——Eagle 浏览器插件与拖拽截图是标杆（[官网](https://cn.eagle.cool)）
- 全局搜索 + 按类型/标签/时间筛选——Raindrop.io 将全文搜索作为 Pro 付费点（[定价页](https://raindrop.io/pro/buy)），说明其价值
- 标签/分组体系——Eagle、Billfish 均以内置智能标签为卖点（[官网](https://cn.eagle.cool)、[billfish.cn](https://www.billfish.cn)）
- 浏览器扩展/分享菜单收录——竞品标配（[官网](https://cn.eagle.cool)）

## 差异化定位

相对上述工具，Curator 的独特组合（Q5、Q7、Q9）：

1. **五类内容统一**：技术栈（独立条目）、产品、设计图（截图/本地图片/网页图片链接）、技术文章、视频链接收进同一个库——现有工具各覆盖一两类，组合使用即用户当下的散落痛点（Q1、Q2）。
2. **与既有收藏/审阅/状态流程一体**：延续 Curator v0.1 的画廊与收件箱体验（意图声明 Initial Scope Signal）。
3. **本地优先、无订阅**：与 Eagle 买断制同属本地阵营（[官网](https://cn.eagle.cool)），且为自有项目零成本。
4. **面向 agent 的开放接口（方向）**：暴露接口让 AI agent 帮梳理/分类/分析（Q5 原话）；定位为下一版方向而非第一版（Q8）。

## 结论

没有单一现成工具覆盖「五类内容统一 + 状态/审阅流程 + 本地优先」的组合；最接近的拼法是 Eagle/Billfish（图片）+ Raindrop.io（链接）+ Notion（笔记），但拼装本身正是用户要解决的散落问题（Q1、Q3：已试过不满意才自建）。竞争层面支持继续在 Curator 上自建。

## Assumptions & Open Questions

- [assumption] 竞品功能/定价信息取自 2026-10 联网检索（出处已附），未逐一安装验证；后续设计阶段如依赖某具体能力，应实测确认。
