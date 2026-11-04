# Performance Validation 问题 — u-全意图

> 输入：[performance-requirements](../../construction/u4-gallery-ui/nfr-requirements/performance-requirements.md)×3（u4/u5/u7；NFR1.2/2.1/2.2/2.4/3.2/3.3/3.5/3.6）、[performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md)×3、[dashboards](../observability-setup/dashboards.md)（观测面）。scalability-requirements/scalability-design 全仓不存在（单机无扩展性面）——如实声明不发明。验证对象=已部署 Curator 0.1.0；自动层证据=今日发布门（`.build/release-gates.xcresult`，2026-11-01 14:00 真跑）。

## 问题清单

（零开放问题——模板四问在本地单机形态映射如下）

- 流量模式（稳态/峰值/突发）？→ 单人单机无并发流量面；「负载」= 千条条目数据集（Debug 菜单千条样本，各 performance-requirements 在案口径）。
- 延迟百分位（p50/p95/p99）？→ 无在线时序——预算以**断言上限**形态承载：200ms（搜索）/300ms（面板+popup）/100ms（切换）/2s（扩展提交超时）/3s（提取 guard）。
- 吞吐必须多少？→ 不适用（无服务端吞吐；本地数据面吞吐=千条 <10ms 量级派生，U1 基准在案）。
- 瓶颈在哪？→ 已知瓶颈面=真实帧率（无头 XCTest 测不了→手动层）；扩展侧=Readability 提取（3s guard 兜底）；图片=Kingfisher 缓存+降采样（u4 设计在案）。

## Consolidated Summary Confirmation

- **验证分层（双层口径，B&T 门裁定延续）**：自动层=XCTest 计时断言+vitest fake timers（今日发布门 238/238+48/48 已含全部计时用例，达标=断言上限内）；**手动层=五项体感——本阶段门上真正停下来请人验**（不再推迟）
- **五项体感验收单**（门上呈验，验一项勾一项）：①千条网格滚动 60fps（NFR3.2）②千条瀑布流滚动 60fps（NFR3.5）③⌘⇧C 面板唤起体感（NFR2.1 动画层）④extension 全链（配对→收录两态+右键→正文可读→降级→重置失效→键盘走查）⑤真实旧库迁移（冒烟位本机无旧库=正常空态，真实迁移需本人旧库场景）
- **nfr-validation-matrix**：逐条 NFR 目标 vs 实际——自动层全部「达标（断言内）」引用今日 xcresult；手动层如实「待门上人验」不虚标
- **容量规划/自动扩缩容**：不适用（单机桌面应用，无扩缩面）；瓶颈分析=已知瓶颈面清单

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
