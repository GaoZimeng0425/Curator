# 单元测试说明 — u1-library-core

## 测试框架与配置

- 沿用既有 XCTest 测试 target `CuratorTests`（`project.yml` 定义，测试 target 默认 nonisolated、app target 默认 MainActor；本单元套件沿用既有 `@MainActor` 套件模式）。
- 无需新增测试配置文件；Pulse 只进 app target，测试 target 不引（容器/日志以记录器协议注入）。

## 本单元的测试命令（首个 Red 前已验证可跑）

Runner 就绪验证（Step 2 用，既有套件 filter 证明 runner 可用）：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/UserStateStoreTests
```

本单元测试命令（Step 3 起新套件逐层追加 filter，全量在本单元内收口）：

```bash
xcodebuild test -scheme Curator \
  -only-testing:CuratorTests/LibraryCoreModelTests \
  -only-testing:CuratorTests/LibraryCoreStoreTests \
  -only-testing:CuratorTests/UnifiedQueryTests \
  -only-testing:CuratorTests/LibraryCoreBenchmarkTests \
  -only-testing:CuratorTests/ThinGalleryModelTests \
  -only-testing:CuratorTests/LibraryCorePortTests
```

新套件文件：`CuratorTests/LibraryCoreModelTests.swift`、`LibraryCoreStoreTests.swift`、`UnifiedQueryTests.swift`、`LibraryCoreBenchmarkTests.swift`、`ThinGalleryModelTests.swift`、`LibraryCorePortTests.swift`（全部 inMemory，零磁盘副作用）。

## 覆盖率目标

- 80% 行覆盖率为**硬门槛**（infrastructure-design Q1=A）：squash 合入前全量测试 + `xcodebuild test -scheme Curator -enableCodeCoverage YES`，`xcrun xccov view --report` 读数。
- 统计口径：同时报告「全 target」与「本单元新增 Swift 文件」两个数值；硬门槛的最终执行口径按 cicd-pipeline 开放项 R-01 在 build-and-test 人门定夺，未定前以两个数值同时呈报、不放宽。

## Mock/Stub 指引

- 不引入 mock 框架：SwiftData 用 `inMemory` 容器隔离（ALWAYS 规则）；跨边界以**记录器协议**（PulseLog 的最小接口）注入，测试用闭包/内存实现替代。
- 合成数据用 `LibraryCoreBuilder`（enum + static）构造五类混合条目，千条基准同源；不依赖 fixtures 文件。

## 测试数据管理

- 全部数据测试内合成、随测随弃；既有 20 用例与 bundle fixtures 保持原样、保持绿（NEVER 规则）。
- 基准阈值取宽松上限（防本机抖动误报），回归红线仍以正确性契约用例为准（tech-stack-decisions T5）。
