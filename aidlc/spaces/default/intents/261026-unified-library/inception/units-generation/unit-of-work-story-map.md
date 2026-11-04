# Unit–故事映射 — Curator 统一资料库

> 一行一个故事（US 编号，与 stories.md 一致）；单元格内多 Unit 以 `;` 分隔——只有承担该故事部分实现的 Unit 才列名。单元内实现顺序见各行备注。

| 故事 | Unit(s) | 目录 | 说明 / 单元内顺序 |
|---|---|---|---|
| US1.1 快速收录面板 | U2; U4 | u2-capture-core; u4-gallery-ui | U2 先类型识别/编排；U4 面板 UI（含技术栈展开变体） |
| US1.2 联网元数据与降级 | U2 | u2-capture-core | MetadataFetcher 在收录编排后接入 |
| US1.3 重复收录检测 | U2 | u2-capture-core | 判重复用 U1 canonicalKey |
| US1.4 拖拽收录与图片落盘 | U2; U3; U4 | u2-capture-core; u3-capture-channels; u4-gallery-ui | U3 ImageStore 落盘；U2 编排；U4 投放 UI |
| US1.5 分享菜单与应用内入口 | U3 | u3-capture-channels | ShareExtension target + 应用内 + 唤起 U4 面板（入口按钮在 U4 顺带） |
| US1.6 技术栈手动收录 | U2; U4 | u2-capture-core; u4-gallery-ui | 面板展开变体 + 落库字段 |
| US2.1 五类分区侧栏 | U4 | u4-gallery-ui | 替换 U1 薄 UI |
| US2.2 设计图瀑布流与大图 | U5 | u5-design-gallery | 挂 U4 设计图分区 |
| US2.3 技术栈组合清单详情 | U4 | u4-gallery-ui | TECH COMBO 编辑器 |
| US2.4 通用状态/收藏/笔记 | U4 | u4-gallery-ui | 五类统一（UserStateStore 语义沿用 U1） |
| US2.5 三态与边界呈现 | U4 | u4-gallery-ui | 贯穿各分区验收 |
| US2.6 类型图标与类型色 | U4 | u4-gallery-ui | TypeBadge（v5 令牌） |
| US3.1 全局搜索 | U1; U4 | u1-library-core; u4-gallery-ui | U1 查询与预计算；U4 搜索框与结果网格 |
| US3.2 类型/标签/时间/状态筛选 | U1; U4 | u1-library-core; u4-gallery-ui | U1 过滤逻辑；U4 FilterBar |
| US3.3 跨类标签体系 | U1; U4 | u1-library-core; u4-gallery-ui | U1 标签频次；U4 侧栏标签组 |
| US4.1 一次性迁移与校验 | U6 | u6-migration | 迁移→校验→首启卡数据 |
| US4.2 报告通道停用 | U6 | u6-migration | 随迁移完成后退役 |
| US4.3 收件箱模式移除 | U4 | u4-gallery-ui | 视图/命令移除 + 退役清单 |
| US5.1 扩展基础收录 | U7; U3 | u7-browser-extension; u3-capture-channels | U3 协议端；U7 popup 与失败态 |
| US5.2 扩展抓文章正文 | U7 | u7-browser-extension | 正文随提交协议携带 |

## 跨单元行说明

- US1.1/US1.4/US1.6（收录链路）与 US3.x（搜索链路）为跨单元行：各 Unit 只承接其所属部分；接口契约由契约设计阶段钉死（见 [依赖 DAG](unit-of-work-dependency.md) 集成点表）。

## 覆盖校验

- 20/20 故事全部指派（US1.x 6、US2.x 6、US3.x 3、US4.x 3、US5.x 2）。
- 每个单元至少承载一行：U1（US3.x）、U2（US1.x）、U3（US1.4/1.5/5.1）、U4（US2.x 等）、U5（US2.2）、U6（US4.1/4.2）、U7（US5.x）。
