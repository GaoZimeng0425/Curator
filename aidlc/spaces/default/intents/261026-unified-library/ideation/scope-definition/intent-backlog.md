# 意图 Backlog — Curator 统一资料库（proto-Units）

> 输入：[范围文档](scope-document.md)、[意图声明](../intent-capture/intent-statement.md)、[可行性评估](../feasibility/feasibility-assessment.md)。条目为 proto-Units（能力级），正式 Unit 划分由 Units Generation 阶段完成。优先级 = MoSCoW（范围文档 Q2）；顺序 = 价值优先（Q3）。

## Backlog

| ID | 能力 | 优先级 | 依赖 | 说明 |
|---|---|---|---|---|
| IB-01 | 内容模型与数据层：五类内容统一建模 + 既有存储重构 | Must | — | 一切的地基（可行性评估）；允许自由重构（可行性 Q4） |
| IB-02 | 核心收录：拖拽 / 快捷键 / 分享菜单 | Must | IB-01 | 每天都会用的入口（价值优先第一步） |
| IB-03 | 五类浏览与详情：画廊/列表/详情适配五类内容 | Must | IB-01 | 设计图为文件型内容，需要图片浏览形态（RAID I1） |
| IB-04 | 设计图存储：复制进库目录统一管理 | Must | IB-01 | 可行性 Q2 |
| IB-05 | 全局搜索 + 按类型/标签/时间筛选 | Must | IB-01, IB-03 | 上千条量级（可行性 Q6） |
| IB-06 | 标签/分组体系（跨五类） | Must | IB-01 | 基本盘（市场调研 Q4） |
| IB-07 | 既有收藏迁移（含状态/标签，附校验） | Must | IB-01 | 发布前必须完成（本阶段 Q5）；风险 R3 |
| IB-08 | Chromium 收录扩展（Chrome/Edge） | Must | IB-02 | Must 中最靠后交付（Q2+Q3）；不阻塞核心收录 |
| IB-09 | 收件箱审阅流程适配五类 | Should | IB-03 | 可只覆盖产品类（范围文档假设） |
| IB-10 | 热度/元数据展示（新类型等价物） | Could | IB-03 | 有余力再做 |

## 范围外对照（不进入 backlog）

iOS/多端、云同步、协作分享、类型间关联、agent 接口、视频分析、文章深度分析——见[范围文档](scope-document.md)「范围外」。

## 价值流

收集（IB-02/IB-08 收进来）→ 沉淀（IB-01/IB-04 存得住、IB-07 旧收藏带得过来）→ 取用（IB-03 看得见、IB-05/IB-06 找得到）→ 延续（IB-09 审阅习惯不断档）。对应意图声明成功标准：随收随得。

## Assumptions & Open Questions

- [assumption] IB-02 与 IB-04 可能在同一批实现（收录动作即落盘）；最终切分留给 Units Generation。
