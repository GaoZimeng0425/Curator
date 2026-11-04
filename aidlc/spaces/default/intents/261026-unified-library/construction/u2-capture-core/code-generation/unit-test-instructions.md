# 单元测试说明 — u2-capture-core

## 测试框架与配置

- 沿用既有 XCTest target `CuratorTests`；新套件沿用 @MainActor 模式（编排器）/ nonisolated（纯函数与 fetch）。
- 网络零真连：全部 fetch 用例经 URLProtocol stub mock session（tech-stack T5）；C1 端口以 inMemory 实现/闭包注入。

## 本单元的测试命令（首个 Red 前已验证可跑）

Runner 就绪验证（Step 2）：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/LibraryCoreStoreTests
```

本单元测试命令（四套件）：

```bash
xcodebuild test -scheme Curator \
  -only-testing:CuratorTests/CaptureTypeInferenceTests \
  -only-testing:CuratorTests/MetadataFetcherTests \
  -only-testing:CuratorTests/CaptureServiceTests \
  -only-testing:CuratorTests/CapturePortTests
```

新套件文件：`CuratorTests/CaptureTypeInferenceTests.swift`、`MetadataFetcherTests.swift`、`CaptureServiceTests.swift`、`CapturePortTests.swift`。

## 覆盖率目标

- 80% 行覆盖率硬门槛（u1 cicd Q1=A，适用每个 Bolt）；`xcodebuild test -scheme Curator -enableCodeCoverage YES` + `xcrun xccov view --report`。
- 双口径呈报：全 target / U2 新增文件；硬门槛适用口径按 cicd-pipeline 留开项（R-01）在 build-and-test 人门定夺，未定前两数值同时呈报、不放宽。

## Mock/Stub 指引

- URLProtocol stub 承载全部网络：断言请求次数（恰两个原始 GET）、方法（GET-only）、超时配置（请求级 2s/资源级 4s）、响应字节上限（HTML 8MB/favicon 1MB 超限降级）。
- C1 端口 inMemory 实现（U1 LibraryCorePortTests 模式）；记录器协议用内存探针断言「留痕不吞错」。

## 测试数据管理

- 全部合成数据测试内构造（视频域名样本、og:meta HTML 样本、超限字节流）；零磁盘副作用；既有 51 用例保持绿（NEVER 规则）。
