# 技术栈决策 — u4-gallery-ui

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。沿用既有技术面；唯一新工具类决策为可访问性 audit。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | UI 框架 | **SwiftUI + @Observable Model**（既有模式：.environment() 注入、视图 @Environment 读取、Model 不持查询结果）；LazyVGrid 惰性网格 | team.md Code Style |
| T2 | 全局快捷键 | **Carbon RegisterEventHotKey**（⌘⇧C 全局唤起，macOS SwiftUI 无原生全局热键；设置可改存 UserDefaults）——唯一新引入的系统 API 面，无第三方库 | NFR2、DESIGN.md v5 |
| T3 | 浮层/面板 | NSPanel（毛玻璃 CapturePanel 非激活样式）+ SwiftUI 浮层骨架（既有 DetailOverlay 模式） | DESIGN.md v5 |
| T4 | 可访问性验证 | **XCUITest accessibility audit**（macOS `XCUIApplication.performAccessibilityAudit`，Q2=A 自动层）+ 人工 VoiceOver 走查清单 | NFR6、Q2=A |
| T5 | 性能验证 | XCTest 计时断言（搜索端到端/面板构建/分区切换，Q1=A 自动层）+ Debug 千条样本人验（帧率）——沿用 U1 测试内基准模式 | NFR1/2/3、Q1=A |
| T6 | 第三方依赖 | **零新增**（Kingfisher 既有头像点保留；Pulse 记录器沿用；图片缩略经 C3 只读面而非本地图片库） | — |

## 工具链

- 构建：XcodeGen/project.yml（唯一事实来源）；SwiftFormat+SwiftLint 本地（四门）。
- 测试：XCTest + XCUITest（audit 用例进 CuratorTests；UI 交互测试不引入第三方快照库——体感项手动验收）。
