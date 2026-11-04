# 单元测试说明 — u6-migration

## 测试框架与配置

- 沿用 XCTest target `CuratorTests`；迁移套件 @MainActor（编排器）。
- 零真数据零磁盘副作用：旧库样本 inMemory 构造、md 样本临时目录生成随测随弃；损坏文件样本同法。
- 不触碰真实用户数据目录（Application Support 的 MigrationReport.json 落盘测试以可注入路径承载）。

## 本单元的测试命令（首个 Red 前已验证可跑）

Runner 验证（Step 2）：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/LibraryCoreStoreTests
```

本单元测试命令：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/MigrationRunnerTests
```

新套件文件：`CuratorTests/MigrationRunnerTests.swift`（含 LegacyFixtures 合成旧库构造器——归并样本/孤儿/四状态矩阵/损坏 md/空库）。

## 覆盖率目标

- 80% 硬门槛（全项目）；xccov 双口径呈报（全 target / U6 新增文件）；挡合入口径按全项目留开项在 build-and-test 人门定夺。

## Mock/Stub 指引

- ItemDraftSource 注入位：临时实现调 URLNormalizer（与 U1 同一语义）；一致性断言钉死 key 推导不漂移。
- C1 端口 inMemory 实现（U1 模式）；记录器协议内存探针（U1 模式）。

## 测试数据管理

- LegacyFixtures（enum+static）合成旧库全景；md 样本临时目录构造（含损坏文件字节）；既有 116 用例保持绿（NEVER 规则）。
