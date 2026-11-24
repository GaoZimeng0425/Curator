# Unit Test Instructions — Android 分享收录 + 手机分类

> 执行纪律（团队裁定，最高优先）：**本阶段一律不执行任何测试**。测试的执行只有两个出口——用户点名，或 build.sh 正式发布门（门 A Swift 全量）。下面记录的精确命令是给那两个出口用的，不是给本阶段用的。

## 框架与配置（现役，无新增）

- **Swift**：XCTest，`CuratorTests/` target（project.yml 管理；动了文件结构先 `xcodegen generate`）。写面用例落新文件 `CuratorTests/RemoteReadWriteFaceTests.swift`，与现役 `RemoteReadTests.swift` 同基建不同文件，命令可精确到文件。
- **Android**：JUnit + Gradle，`android/app/src/test/java/dev/curator/reader/`（现役 4 类 21 用例）。写面用例落 `data/ShareContentMapperTest.kt` 与 `data/DtoWriteFaceTest.kt`。
- runner 就绪核验：两套基建均现役在役（Swift 251 用例 / Kotlin 21 用例口径），无新配置文件要写；本步骤仅核验 + 记录命令。

## 精确运行命令（仅限用户点名或 build.sh 门使用）

**本功能块 Swift 侧（精确到测试类）：**

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/RemoteReadWriteFaceTests
```

**本功能块 Android 侧（精确到测试类）：**

```bash
./gradlew :app:testDebugUnitTest --tests "dev.curator.reader.data.ShareContentMapperTest" --tests "dev.curator.reader.data.DtoWriteFaceTest"
```

禁止裸跑全量（`xcodebuild test` 不带过滤 / `./gradlew test`）——Build and Test 阶段按本文件执行，其他命令一律不合法。

## 增补批次（Step 12-18 · 2026-11-23）

**Swift 侧（浏览维度契约，新文件 `CuratorTests/RemoteReadBrowseFaceTests.swift`，8 用例）：**

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/RemoteReadBrowseFaceTests
```

**Android 侧（CGNAT 段内外，`ConnectionPayloadTest` 增 4 用例）：**

```bash
./gradlew :app:testDebugUnitTest --tests "dev.curator.reader.ConnectionPayloadTest"
```

执行口径不变：写而不自跑——出口仍是用户点名或 build.sh 门（门 A 收 Swift 全量、门 B 收 Android 全量）。

## 覆盖率目标

- 团队口径：**无最低阈值门**；80% 行覆盖率是发布时人工查看的目标值，build.sh 门 A 开 `-enableCodeCoverage YES` 留档。
- 本功能块新增用例量（Minimal 策略）：Swift ~8、Kotlin ~6，覆盖每条 FR 的可验证点与各组件 happy path 下限。

## 隔离与数据管理（沿用现役模式，测试不得污染真实容器/用户数据）

- **Swift**：FileStore 注入临时目录；`RemoteReadServer(hostProvider:portProvider:)` 注入 127.0.0.1 + 随机端口保持封闭；`WikiCaptureSubmitting` 用测试桩（created/existing 两态可控）；HTTP 客户端用现有测试基建的真实回环请求（照 `RemoteReadTests` 现役写法）。
- **Android**：纯函数直测（ShareContentMapper 无 IO）；DTO 用 resources fixture 钉漂移（照 `DtoTest` 现役四 fixture 模式增补写面 fixture）；Repository 层不新增模拟 HTTP 框架。

## Mock/Stub 指引

- 收录编排一律打桩不打真网（`MetadataFetching`/`ArticleExtracting` 端口现役已有桩模式）。
- 移动语义测试用临时目录真实 FileStore 走全链（建目录/拒 `..` 是文件系统行为，不 mock）。
- 断言强度：每用例至少一个硬断言；禁止恒真断言（Construction 测试标准）。
