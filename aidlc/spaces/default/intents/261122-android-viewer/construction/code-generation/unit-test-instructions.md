# Unit Test Instructions — 261122-android-viewer（零单元，express）

> Testing Contract：custom（契约用例与实现同批交付；**写而不自跑**，执行收口 build.sh 发布门或用户点名）。Minimal 策略：每需求至少 1 测 + 每组件 1 条 happy path；存量套件保持绿。

## macOS 侧（既有 runner，无新配置）

- 框架：XCTest（既有 CuratorTests target，fixtures/临时目录注入模式照旧）。
- 本单元测试文件：`CuratorTests/RemoteReadTests.swift`（唯一新增；不改动既有用例）。
- 精确的单元级命令（仅用户点名时；正常收口是 build.sh 门 A 全量执行）：
  ```
  xcodebuild test -scheme Curator -only-testing:CuratorTests/RemoteReadTests
  ```
- 全量收口命令（本单元的正式验证口径）：
  ```
  ./build.sh
  ```
- 隔离手段：`RemoteReadTokenStore` 用临时目录注入；`RemoteReadServer` 用临时高位端口真收发（沿用 CaptureServerTests 模式）；`WikiLibrary` 用内存桩/临时资料库目录；不产生真实容器副作用。
- 覆盖目标：80% 行覆盖率保留为目标值（无阈值门，发布时人工查看留档）。

## Android 侧（新工程自带 runner）

- 框架：JUnit4 + kotlinx-coroutines-test + MockWebServer（OkHttp）；测试位于 `android/app/src/test/`，fixtures 放 `src/test/resources/`。
- 精确的单元级命令（Build and Test 阶段执行；JDK 为 Homebrew OpenJDK 17，`/usr/libexec/java_home` 找不到它，须先注入 JAVA_HOME）：
  ```
  export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
  cd android && ./gradlew :app:testDebugUnitTest --tests 'dev.curator.reader.*'
  ```
- 构建命令：
  ```
  cd android && ./gradlew assembleDebug
  ```
- 预期产物：`android/app/build/outputs/apk/debug/app-debug.apk`。
- Mock 指引：网络层一律 MockWebServer 桩（勿 mock Retrofit 接口本身）；仓库层用假 ReadApi 结果对象；DataStore 用临时测试目录。
- 覆盖目标：Minimal——每条需求至少 1 测、每组件 1 条 happy path；不设阈值门。
- 界面不自测：UI 效果由用户在检查点眼验（与仓库测试纪律同口径）。

## 写而不自跑清单（本阶段产物）

- `CuratorTests/RemoteReadTests.swift` —— 由 build.sh 门 A 执行（Step 6 收口）。
- `android/app/src/test/**` —— 由 Build and Test 阶段的 `testDebugUnitTest` 执行。
