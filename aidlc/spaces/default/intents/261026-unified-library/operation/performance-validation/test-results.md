# 验证结果 — u-全意图

> 输入：[load-test-plan](load-test-plan.md)、[performance-requirements](../../construction/u7-browser-extension/nfr-requirements/performance-requirements.md)、[performance-design](../../construction/u7-browser-extension/nfr-design/performance-design.md)、[dashboards](../observability-setup/dashboards.md)。自动层证据=今日发布门真跑（`.build/release-gates.xcresult` + vitest，2026-11-01 14:00–14:05，部署的同一构建）；延迟以断言上限承载（无在线时序）。

## 自动层（今日真跑实测）

| 用例（代表） | 预算 | 实测 | 判定 |
|---|---|---|---|
| GalleryModelTests.testThousandItemSearchDerivationUnder200ms | <200ms | **28ms**（通过，~7× 余量） | PASS |
| GalleryModelTests.testThousandItemPartitionSwitchDerivationUnder100ms | <100ms | **24ms** | PASS |
| HotkeyCenterTests.testHotkeyToPanelModelReadyUnder300ms | <300ms | **205ms** | PASS |
| LibraryCoreBenchmarkTests.testPartitionSliceFetchUnderBudget | U1 预算 | 30ms | PASS |
| LibraryCoreBenchmarkTests.testThousandItemRepresentativeQueryComboUnderBudget | U1 预算 | 23ms | PASS |
| CaptureServerTests.testSlowSubmitterHitsFiveSecondBudget | 5s 预算 | 5.05s（预算行为用例本身） | PASS |
| vitest：popupState 初始态零异步依赖（NFR2.4） | <300ms | 断言通过（48/48 内） | PASS |
| vitest：captureClient 2s 超时/提取 3s guard 双臂（fake timers） | 2s/3s | 断言通过 | PASS |
| 全量门 | — | Swift 238/238 + vitest 48/48 | PASS |

## 手动层（五项体感——门上呈验，人裁决「使用中验」）

| # | 验收项 | 状态 |
|---|---|---|
| ① | 千条网格滚动 60fps（Debug 菜单千条样本） | **使用中验**（门人裁决 2026-11-01：不阻断，日常使用自然验收） |
| ② | 千条瀑布流滚动 60fps（同上，设计图分区） | **使用中验**（门人裁决 2026-11-01：不阻断，日常使用自然验收） |
| ③ | ⌘⇧C 面板唤起体感（动画/焦点层，自动层已证数据就绪 205ms） | **使用中验**（门人裁决 2026-11-01：不阻断，日常使用自然验收） |
| ④ | extension 全链（配对→收录两态+右键→正文可读→降级→重置失效→键盘走查） | **使用中验**（门人裁决 2026-11-01：不阻断，日常使用自然验收） |
| ⑤ | 真实旧库迁移（本机无旧库=正常空态；需本人旧库场景） | **使用中验**（门人裁决 2026-11-01：不阻断，日常使用自然验收） |

## 瓶颈分析

已知瓶颈面（非缺陷，设计在案）：真实帧率只能人测（无头 XCTest 限制）；Readability 提取受页面复杂度影响（3s guard 兜底+无 body 降级提交）；缩略图首载受磁盘 IO（Kingfisher 缓存+降采样收敛）。容量规划/自动扩缩容：不适用（单机桌面应用）。
