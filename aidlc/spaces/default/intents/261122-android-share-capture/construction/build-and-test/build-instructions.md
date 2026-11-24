# Build Instructions — Android 分享收录 + 手机分类

> 本机即唯一环境（单人单机，无 CI/staging/production）。执行口径遵守团队裁定：测试执行收口 build.sh 门与用户点名。

## 依赖安装

- Swift 侧：SPM 依赖（Kingfisher/Pulse/swift-c-mark）由 Xcode 构建自动解析，`Package.resolved` 锁定，无手动步骤。
- extractor：npm 子包独立（本意图未触碰），无需安装动作。
- Android：`android/` Gradle wrapper 自含（8.14.3），AGP/Kotlin 版本在根 `build.gradle.kts` 声明；首次构建自动拉依赖。

## 环境设置

- 无环境变量要求；构建配置唯一事实来源 `project.yml`（动了文件结构先 `xcodegen generate`——本轮已执行）。
- 发布流水线用自签证书 `octok-dev`（已在钥匙串）。

## 构建命令

**Mac 主线（本阶段执行 = `./build.sh`，用户 2026-11-21 既定授权的完整流水线）：**
1. 门 C 格式：`swiftformat --lint`（+ extractor `npx prettier --check`）
2. 门 D 静态检查：`swiftlint`（+ extractor `eslint`）
3. 门 A 全量单测：`xcodebuild test -scheme Curator -enableCodeCoverage YES`（含本轮新增 `RemoteReadWriteFaceTests` 11 用例；xcresult 留档）
4. 门 A′/A″ extractor 构建 + vitest（extractor 本轮未触碰，预期绿）
5. Release archive → 自签 codesign → DMG → 装 `/Applications` → 冒烟自检（`--curator-dump-stats --curator-autoquit`，退出码 0 为过）→ 重启正式实例

**Android 侧（编译验证，代码生成阶段已执行过；测试执行另行裁定）：**
- 编译：`(cd android && ./gradlew :app:compileDebugKotlin)`
- 单测（仅用户点名时执行）：`(cd android && ./gradlew :app:testDebugUnitTest --tests "dev.curator.reader.data.ShareContentMapperTest" --tests "dev.curator.reader.data.DtoWriteFaceTest")`

## 构建验证

- build.sh 退出码 0 = 门全绿 + 安装 + 冒烟通过（本轮完成的判定线）。
- 冒烟自检输出统计（条目数/图片数）人工可读。

## 常见问题

- xcodebuild resultBundlePath 不覆盖既有文件：build.sh 已内建清理。
- bash 变量引用后勿直接跟全角字符（吸进变量名）：一律 `${VAR}`。
- 第三方覆盖窗（NemoNotch 等）可能干扰 XCUI 事件合成——门 A 不含 XCUI，无此面。

## 增补批次更新（2026-11-23）

- build.sh 新增**门 B（Android）**：门 A″ 后执行 `assembleDebug + :app:testDebugUnitTest`（脚本内自带 JAVA_HOME 注入，日志 `.build/gate-android.log`）。
- 本轮权威验证口径：`./build.sh` 全量（macOS 侧改动大，必跑全流水线；门 A 首跑 RemoteReadWriteFaceTests + RemoteReadBrowseFaceTests，门 B 首跑 Android 全量单测含 ConnectionPayloadTest 增补）。
