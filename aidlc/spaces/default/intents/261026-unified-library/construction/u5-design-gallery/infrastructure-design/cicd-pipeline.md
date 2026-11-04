# 交付流水线设计 — u5-design-gallery

> 输入：[性能设计 performance-design](../nfr-design/performance-design.md)、[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。沿用已批本地流水线（四门必过、80% 硬门槛）；无 CI、无云设施；本文件落 U5 特有内容。

## U5 的质量门执行

| 门 | U5 内容 |
|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 185 用例 + U5 新增，零削弱） |
| B 覆盖率 ≥80%（硬） | xccov 双口径呈报（全 target / U5 新增文件）；纯函数内核与 Model 全覆盖 |
| C SwiftFormat | `swiftformat --lint` 不过即挡入 |
| D SwiftLint | 0 error |

## 本单元测试命令（scoped）

- Runner 验证：`xcodebuild test -scheme Curator -only-testing:CuratorTests/GalleryModelTests`（既有绿）
- U5 套件（名称以 code-generation 计划为准）：`xcodebuild test -scheme Curator -only-testing:CuratorTests/MasonryLayoutTests -only-testing:CuratorTests/BatchTaggingTests -only-testing:CuratorTests/OverlaySequenceTests -only-testing:CuratorTests/DesignGalleryModelTests`（纯函数内核 + 三态状态机 + Model 计时；audit 扩展并入既有 GalleryAccessibilityAuditTests 跑）
- **体感验收清单**（人工层，build-and-test 人门呈报勾选）：千条瀑布流滚动 60fps、⌘点选/空格多选与批量打标签往返、大图 ←→/Esc 返回保持滚动位、VoiceOver 走查（卡片标签/选中宣告/操作条计数）。

## 无挂起接缝

- C3 只读面已由 u3 落地并注入组合根（u5 直接消费）；无 C1/C2 增补请求；零新依赖——本单元无流水线挂钩例外。

## 与后续阶段衔接

- build-and-test 执行四门并呈报体感清单（含 u4 GalleryAccessibilityAuditTests 偶发跟踪项）；ci-pipeline 按「无 CI」豁免记录。
