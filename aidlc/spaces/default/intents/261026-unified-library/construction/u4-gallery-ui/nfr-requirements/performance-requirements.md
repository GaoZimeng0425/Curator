# 性能需求 — u4-gallery-ui

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。ui 类型按 `produces_kinds` 产性能需求；验证口径为本阶段 Q1=A 双层（可自动的计时断言 + 帧率体感手动验收）。

## 性能目标（继承 inception NFR 并拆子号）

| ID | 需求 | 验证（双层口径） |
|---|---|---|
| NFR1.2 | 搜索 UI 端到端：输入事件→GalleryModel 查询→结果数据就绪（含 U1 纯函数查询与预计算命中）< 200ms（千条量级；NFR1 的 UI 侧） | 自动：XCTest 计时断言（千条合成样本，输入→数据就绪）；与 U1 数据侧断言（u1 自有子号）互补 |
| NFR2.1 | 收录面板唤起：快捷键/「+」→面板视图构建且输入框聚焦的数据就绪 < 300ms（NFR2 的 UI 侧；系统快捷键注册开销不计入窗口） | 自动：面板 Model 构建数据就绪计时断言；弹出动画体感手动验收 |
| NFR2.2 | 面板提交流程：Enter→C2 submit 返回→面板关闭反馈，同步等待 ≤ C2 上界（fetch 最坏 ≈8s，u2 口径）；降级路径反馈即时 | 自动：submit 挂起期进行中状态断言（Model 态）；体感手动 |
| NFR3.2 | 滚动 60fps：卡片网格千条+缩略图滚动目标 60fps，缩略图渐进加载不阻塞滚动（NFR3 的 UI 侧；数据侧子项已由 u1 钉死） | 手动：Debug 菜单千条样本人验（无头 XCTest 测不了真实帧率——双层口径的显式分工） |
| NFR3.3 | 列表数据切换：分区切换/筛选变更→主区域数据就绪 < 100ms（体感即时） | 自动：Model 派生计时断言（千条样本） |

## 资源与渲染约束

- 卡片网格使用 LazyVGrid/LazyHGrid 惰性布局；缩略图渐进加载（设计图占位期经 C3 thumbnail 增补面；其他类无图）。
- Model 不持查询结果（派生计算）；搜索输入防抖 ≤50ms（超时内合并 keystroke）。
- 千条渲染分页/惰性：网格只实例化可视行（SwiftUI 惰性容器保证，验收以体感+Instruments 抽查）。
