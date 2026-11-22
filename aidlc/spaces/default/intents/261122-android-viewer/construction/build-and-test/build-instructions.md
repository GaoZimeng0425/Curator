# Build Instructions — 261122-android-viewer（零单元，express / Minimal）

## 前置环境

- macOS 侧：Xcode 27 工具链 + XcodeGen（既有）；无需新装依赖（本特性 Swift 零新依赖）。
- Android 侧：SDK `~/Library/Android/sdk`（platforms 34/35/36、build-tools、platform-tools 已装，licenses 已接受）；JDK = Homebrew OpenJDK 17（`/usr/libexec/java_home` 找不到，须手动注入 JAVA_HOME）；gradle wrapper 已入库（8.14.3，无需系统 gradle）。

## 环境变量

```
export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
export ANDROID_HOME="$HOME/Library/Android/sdk"
```

## 构建命令

- macOS 完整流水线（含门 C/D/A 格式/静态/全量单测、archive、DMG、安装、冒烟、重启）：
  ```
  ./build.sh
  ```
- macOS 快速编译验证（不动文件结构时无需 xcodegen）：
  ```
  xcodebuild build -scheme Curator
  ```
- Android debug APK：
  ```
  cd android && ./gradlew assembleDebug
  ```
  产物：`android/app/build/outputs/apk/debug/app-debug.apk`

## 构建验证步骤

1. macOS：build.sh 退出码 0（门 A 全量单测 + 冒烟 `--curator-dump-stats --curator-autoquit` 内含）。
2. Android：`assembleDebug` BUILD SUCCESSFUL 且 APK 文件存在、非零大小。
3. 本阶段新增源码后如有 macOS 结构变更：先 `xcodegen generate` 再跑 build.sh。

## 常见问题排查

- gradle 报 `SDK location not found` → 确认 `android/local.properties` 的 `sdk.dir`。
- gradle 报 JAVA 版本问题 → 确认 JAVA_HOME 注入（Homebrew OpenJDK 17）。
- 首次构建慢 → Maven/Google 依赖下载，属正常；wrapper 已锁版本。
- macOS 门 C/D 格式违规 → `swiftformat Curator CuratorTests ShareExtension` 修复模式后重跑 build.sh。
