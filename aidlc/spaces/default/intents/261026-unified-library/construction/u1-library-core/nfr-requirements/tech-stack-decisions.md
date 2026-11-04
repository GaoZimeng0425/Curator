# 技术栈决策 — u1-library-core

> 输入：[功能设计 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。沿用仓库既有技术面（CodeKB：Swift 6.0 / SwiftUI / SwiftData / XcodeGen），本单元**不引入新框架**，仅落决策与验证方式。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 持久化 | **SwiftData 单一 ModelContainer**（ADR-001）：LibraryItem + UserMark 同容器；沿用 `UserStateStore(inMemory:)` 初始化模式便于测试隔离。备选 Core Data（更重、无必要）与文件 JSON（失去查询能力）均否 | ADR-001、[architecture] |
| T2 | 查询层形态 | **enum 命名空间 + static 纯函数**（沿用既有 `LibraryQuery`/`URLNormalizer` 模式，CodeKB `code-structure.md`）：过滤/排序/分区不在 store 持状态，天然可测、可在任意线程调用 | BR3.2 |
| T3 | key 推导 | **沿用 URLNormalizer 语义**（ADR-004）：既有 20 用例即契约；按项目 ALWAYS 规则，任何 key 推导变更附带存量兼容评估 | ADR-004、project.md |
| T4 | 测试隔离 | **`UserStateStore(inMemory: true)`** 模式推广到新容器：测试零磁盘副作用（项目 ALWAYS 规则；既有全部套件既定模式） | project.md |
| T5 | 性能验证 | **测试内基准**（本阶段 Q1=A）：XCTest 千条合成数据查询计时断言，随每次本地测试自动验证；不引入 Instruments 专项/外部基准工具 | NFR1.1、NFR3.1 |
| T6 | 第三方依赖 | **零新增**：本单元不触网络（Kingfisher 属图片加载，U3/U4 使用）；薄切片 UI 用原生 SwiftUI | NFR7.1 |
| T7 | 代码风格 | SwiftFormat（格式）+ SwiftLint（规则），本地运行不入 CI（团队规则 `team.md` `## Code Style`）；配置文件随本单元功能块落地时建立 | team.md |

## 性能预算的数据侧落实（测试内基准）

数据侧归属本单元的两项 inception NFR，按 T5 以 XCTest 基准钉住（千条合成数据，`inMemory` 容器，随本地测试自动验证）：

| ID | 数据侧需求 | 断言方式 |
|---|---|---|
| NFR1.1 | 千条量级下，搜索查询（含 searchText 匹配 + 类型/筛选/排序组合）单次执行 < 200ms 的数据侧预算 | XCTest 计时断言：千条合成数据上跑代表性查询组合，断言耗时上限；预算含余量（UI 呈现开销归属 U4） |
| NFR3.1 | 滚动 60fps 的数据侧前提：单次查询/分区切片主线程单次执行有界（< 16ms 量级的分区级取数），不因数据层卡顿掉帧 | XCTest 计时断言：分区/切片级纯函数调用耗时上限；整页渲染与缩略图加载归属 U4/U5 |

- 基准数据用合成构造（Builder 生成千条五类混合），不依赖 fixtures 文件，避免磁盘副作用。
- 计时断言阈值取宽松上限（防 CI 机器抖动误报；本仓库无 CI，本地跑），回归红线仍以正确性契约用例为准。

## 工具链

- 构建：XcodeGen（`project.yml` 唯一事实来源，ALWAYS 规则）；macOS 最新-only。
- 测试：XCTest（既有 target 扩展）；验证命令 `xcodebuild test -scheme Curator -enableCodeCoverage YES`（已批准记录）。
- 格式/静态检查：SwiftFormat + SwiftLint 本地执行。
