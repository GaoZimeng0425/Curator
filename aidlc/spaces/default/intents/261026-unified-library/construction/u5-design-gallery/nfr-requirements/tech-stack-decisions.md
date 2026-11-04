# 技术栈决策 — u5-design-gallery

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。沿用既有技术面；本单元无新工具类决策，全部为既有面在瀑布流场景的落位。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 瀑布流虚拟化 | **SwiftUI 原生懒容器**（fd Q2=A）：按列分组 Lazy 布局 + 列宽自适应 220-280pt；零新依赖、平台优化承接 60fps；自研虚拟化复杂度高且无原生兜底，弃 | NFR3.5、fd Q2=A |
| T2 | 图片加载 | **KFImage(fileURL) 既有通道**（缩略图与大图渐进：缩略先行、原图异步替换）——Kingfisher 为既有单点依赖，不为此新增加载框架；解码异步不占滚动关键路径 | NFR3.5、u4 惯例 |
| T3 | 可测内核 | 纯函数内核沿 GalleryContentKit 惯例：MasonryLayout（列数/分列/冻结）、BatchTagging（并集归一）、OverlaySequence（邻居）——XCTest 直接钉 | ALWAYS 改行为必测 |
| T4 | 性能验证 | **双层口径沿用 u4 Q1=A**：自动层=XCTest 计时断言（分列千条、快照构建）+ 布局稳定性断言；手动层=Debug 千条样本人验帧率（可选 Instruments 抽查） | NFR3.5 |
| T5 | 可访问性验证 | XCUITest accessibility audit 沿用（u4 T4 通道），瀑布流新交互面（多选/操作条/大图切换）入 audit 与人工 VoiceOver 清单 | NFR6.3 |
| T6 | 第三方依赖 | **零新增**（Kingfisher/Pulse 既有；数据经 C1 端口、图片经 C3 只读） | — |

## 工具链

- 构建：XcodeGen/project.yml（唯一事实来源）；SwiftFormat+SwiftLint 本地（四门）。
- 测试：XCTest（纯函数内核+Model 计时）；视图层不做快照测试（项目惯例），帧率体感手动验收。
