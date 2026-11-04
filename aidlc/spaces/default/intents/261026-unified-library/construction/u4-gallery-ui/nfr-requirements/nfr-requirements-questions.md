# NFR 需求问题 — u4-gallery-ui

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [性能] UI 侧性能目标的验证口径（NFR1/2/3）？

背景：NFR1 搜索 200ms（数据侧 U1 已钉）；NFR2 面板唤起 300ms；NFR3 滚动 60fps。UI 侧在无头 XCTest 里测不了真实渲染帧率。

A. 双层口径——可自动的自动（搜索端到端：输入→模型查询→结果数据就绪 计时断言；面板：快捷键→面板视图构建数据就绪 计时断言），渲染帧率与体感手动验收（Debug 菜单千条样本 + 人验）
B. 全手动——三个目标全用 Debug 数据人工体验验收（无自动断言）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [可访问性] NFR6 基线的验收方式？

背景：NFR6 全键盘可达 + VoiceOver 基本可用。

A. 双层——自动：关键视图跑 XCUITest accessibility audit（macOS 支持）；人工：VoiceOver 走查清单（键盘焦点顺序/标签可读性）在验收门勾选
B. 仅人工走查
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **UI 性能双层口径**：搜索端到端与面板构建数据就绪做计时断言（自动）；帧率与体感用 Debug 千条样本手动验收。
- **可访问性双层**：XCUITest accessibility audit（自动）+ VoiceOver 走查清单（验收门勾选）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
