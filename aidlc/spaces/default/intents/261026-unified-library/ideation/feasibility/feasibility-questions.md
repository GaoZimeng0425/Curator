# 可行性与约束问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母（多选写 `A, C`），或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [开发] 浏览器收录要覆盖哪些入口？（可多选）

背景：你把「浏览器扩展/分享菜单收录」列为基本盘能力（市场调研 Q4）。浏览器扩展的开发成本随目标浏览器不同差别很大。

A. Safari（可用 Safari Web Extension，与系统集成最深）
B. Chrome/Edge 等 Chromium 浏览器（一套 Manifest 扩展可覆盖多家）
C. 第一版先不写扩展——用系统分享菜单 + 拖拽，扩展放后面
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：Chrome/Edge 等 Chromium 浏览器，一套 Manifest 扩展覆盖多家）

## Q2. [开发] 收进来的图片文件存在哪？

背景：设计图有截图、本地图片、网页图片（意图声明）。本地图片和网页图片会涉及文件落盘方式，影响后续数据设计。

A. 复制进 Curator 自己的资料库目录统一管理（不怕原件被移动/删除）
B. 保留在原位置，Curator 只记引用（省空间，但原件移动后失效）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：复制进 Curator 自己的资料库目录统一管理，不怕原件被移动/删除）

## Q3. [开发] 系统环境约束：macOS 最低兼容到哪？

A. 只跟最新 macOS——可以放心用最新系统特性
B. 兼容近 2-3 个大版本——少用太新的特性
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：只跟最新 macOS，可放心用最新系统特性）

## Q4. [开发] Curator v0.1 的既有数据怎么处理？

背景：现状是"报告文件解析 + 用户状态叠加"的文件式存储（架构师已核对代码）。这次扩展会动到数据层。

A. 可以自由重构——必要时写迁移，把现有收藏带过来
B. 尽量兼容现有格式——在旧格式上加新类型
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：自由重构——必要时写迁移，把现有收藏带过来）

## Q5. [产品] 期望的推进节奏？

A. 尽快——1-2 周内先用上核心收录能力
B. 稳步——几周时间把第一版做扎实
C. 不设限——按流程走，质量优先
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：稳步——几周时间把第一版做扎实）

## Q6. [开发] 素材量级预期？

背景：影响本地存储与检索的性能要求（几百条和几万条的设计压力不同）。

A. 数百条（现有收藏的量级）
B. 上千条（持续收藏一年以上）
C. 上万条或更多
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：上千条——持续收藏一年以上的量级）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
