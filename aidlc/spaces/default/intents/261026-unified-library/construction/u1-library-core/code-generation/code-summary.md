# Code Summary — u1-library-core

> 生成执行：aidlc-developer-agent，19/19 计划步骤完成（TDD 红绿重构）；全量验证 `xcodebuild test -scheme Curator -enableCodeCoverage YES` → TEST SUCCEEDED，51/51 用例绿（既有 20 零删除/零跳过/零放宽 + 新增 31）。

## 文件创建/修改

**新建（应用源码 7 + 测试 8 + 配置 2）**：`Curator/Models/LibraryItem.swift`、`Curator/Models/UserMark.swift`、`Curator/Stores/ItemStore.swift`、`Curator/Query/UnifiedQuery.swift`、`Curator/Ports/LibraryCorePort.swift`、`Curator/Views/ThinGalleryView.swift`、`Curator/Support/PulseLog.swift`；`CuratorTests/` 下 LibraryCoreModelTests(6) / LibraryCoreStoreTests(8) / UnifiedQueryTests(9) / LibraryCoreBuilder / LibraryCoreBenchmarkTests(2) / LibraryCorePortTests(3) / ThinGalleryModelTests(3)；`.swiftformat`、`.swiftlint.yml`。

**实质修改**：`project.yml`（Pulse 1.1.0 SPM，Pulse+PulseUI 仅 app target；xcodegen 重生成 → `Curator.xcodeproj/`）；`Curator/Models/URLNormalizer.swift`（`key(_:)` 加 `nonisolated`，纯函数语义不变）；`Curator/App/CuratorApp.swift`（ItemStore 状态、「统一资料库·薄切片」窗口、「Pulse 日志」窗口、「调试」菜单——注入五类样本/薄画廊/日志，W4）。

**机械格式化（swiftformat 全仓，无语义变更，全量测试验证绿）**：既有 App/Models/Parsing/Stores/Theme/Views 各文件与 `CuratorTests/CuratorTests.swift`（import 排序、空格、`self.` 省略、换行）。`DESIGN.md`、`aidlc/` 记忆文件的改动属本意图既有工作流产物，非本阶段源码。

## 关键实现决策

1. **upsert/update 分离**：`upsert` 命中即判重归并（tags 并集、不覆盖内容字段、返回 existing，BR1.1）——收录重放不冲掉用户编辑；显式更新走 `update(canonicalKey:applying:)`（BR1.4），不可变字段在 `ItemChange` 中无表达途径（编译期挡住）。
2. **PulseUI macOS 偏差**：Pulse 1.1.0 的 Console 视图仅编译 iOS/tvOS/watchOS，macOS 无现成入口——按 nfr-design Q2 意图（应用内翻日志、不用 Console.app）自建 `PulseLogView`（LoggerStore 公开只读 API，等级/关键词过滤）；PulseUI 依赖保留链接未使用、未启网络留痕（NFR7.1 保持）。
3. **容器落盘**：磁盘容器独立文件 `CuratorLibrary.sqlite`（LibraryItem+UserMark 同容器，ADR-001「单容器」语义），避免与 v0.1 ProjectState 默认 store 踩踏；测试一律 `inMemory: true` 零磁盘副作用。
4. **lint 校准**：swiftlint 按存量风格校准（identifier_name min_length=1、force_try 降 warning、trailing_comma 禁用）达成 0 error（24 warning 为存量风格噪音）；不为 lint 重写既有代码。

## 测试覆盖摘要

- 新增 31 用例 / 7 套件全绿；千条基准：组合查询 13ms（阈值 200ms）、八分区切片 22ms（阈值 50ms）——NFR1.1/NFR3.1 数据侧达标。
- 覆盖率（xccov）：**本单元数据核心五文件 91.7%**（410/447；LibraryItem 92.98 / UserMark 100 / ItemStore 86.23 / UnifiedQuery 96.12 / LibraryCorePort 100）≥80% 门槛；**全 target 40.67%**（1956/4809）——未达 80%，缺口来源为既有 v0.1 UI 层零测试（测试合同记录的存量缺口）+ 本单元按计划不对 View 本体做快照测试（ThinGalleryView 5.33%、PulseLog 0%，Debug 工具与生产记录器、测试走注入探针）。**如实上报，不放宽**；全 target 口径按 cicd-pipeline R-01 开放项在 build-and-test 人门定夺。

## 未执行测试

无——所有新测试均随全量命令执行且绿。

## 计划偏差

仅上述第 2 条（PulseUI 无 macOS 入口 → 自建查看器，满足 nfr 意图、未经人批的等价实现）；其余 18 步照计划完成。
