# Technology Stack — Curator

## 语言与运行时
- Swift 6.0（`SWIFT_VERSION`；`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor` + `SWIFT_APPROACHABLE_CONCURRENCY`），部署目标 macOS 15.0
- Kotlin 2.2.20（jvmTarget 17；kotlinx-serialization / compose 两个编译器插件），minSdk 26 / targetSdk & compileSdk 36（v0.2.0 新增）
- TypeScript（extractor 包，target ES2022，strict；rolldown 打 IIFE platform browser）
- Bash（build.sh / scripts/build-extractor.sh）

## UI 框架
- SwiftUI（Scene/WindowGroup/Settings/NavigationSplitView；@Observable 状态对象经 .environment() 注入）
- AppKit 混用：非激活玻璃 NSPanel（快捷收录/toast）、NSEvent 本地键盘 monitor、NSOpenPanel、NSTableView/NSTextView 判定
- WebKit：WKWebView 四个隔离家族——正文渲染池（JS 关 + CSP + 导航拦截）、离屏提取器（JS 开 + nonPersistent）、B 站播放器（player.bilibili.com）、原文查看器（原页隔离实例）
- Jetpack Compose（Android，v0.2.0 新增）：Material3 + compose-bom 2025.10.01、Navigation Compose、WindowSizeClass（手机单栏 / pad list-detail 双栏）、恒定深色主题（Grok 风：纯黑底、无分割线、浅底黑字主按钮）
- Android WebView：B 站 iframe 播放器与原文直访（隔离 AndroidView 实例，onRelease destroy）

## 系统框架
- Network.framework（NWListener/NWConnection，手写 HTTP/1.1 帧——回环写面与 tailnet 读面同构约定）
- SwiftData（仅旧代遗留：迁移源 CuratorLibrary.sqlite + ProjectState 容器）
- CryptoKit（SHA256：WikiID/token 比较折叠）、Security（SecRandomCopyBytes token）
- CoreImage（CIQRCodeGenerator 配对二维码，零新增依赖）
- Carbon HIToolbox（RegisterEventHotKey 全局热键）
- ApplicationServices/AX（前台浏览器读取）、ImageIO/UniformTypeIdentifiers（图片解码与缩略图）
- Combine 仅经 NotificationCenter publisher 使用（未引第三方响应式）
- Android 侧：OkHttp/Retrofit 网络栈、DataStore Preferences、zxing（条码）、Coil（图片）

## Swift Package Manager 依赖（project.yml `from:` 约束）
| 包 | 约束 | 在案解析版（team.md） | 用途 |
|---|---|---|---|
| Kingfisher | from 8.0.0 | 8.13.0 | 网格卡片图片下载/内存+磁盘缓存（KFImage） |
| Pulse / PulseUI | from 1.0.0 | 1.1.0 | 数据层错误本地留痕（storeMessage 直写；不启用网络留痕） |
| swift-cmark（cmark-gfm + cmark-gfm-extensions） | from 0.9.0 | 0.9.x | GitHub 同款 Markdown→HTML（表格/删除线/autolink/tasklist/tagfilter） |

## Gradle 依赖（android/，v0.2.0 新增）
| 包 | 版本 | 用途 |
|---|---|---|
| AGP（com.android.application） | 8.13.0 | Android 构建插件（根 build.gradle.kts 声明） |
| Kotlin Android / compose / serialization 插件 | 2.2.20 | 三个 org.jetbrains.kotlin 插件 |
| compose-bom | 2025.10.01 | Compose 版本对齐平台 |
| activity-compose / navigation-compose / lifecycle-viewmodel-compose | 1.11.0 / 2.9.0 / 2.9.0 | 单 Activity + 导航 + VM |
| material3-window-size-class + androidx.window | 1.3.0 | FR8.1 pad 双栏 |
| datastore-preferences | 1.1.7 | FR7.1 连接配置持久化 |
| kotlinx-serialization-json | 1.9.0 | DTO（与服务端逐字段同名） |
| retrofit + retrofit2-kotlinx-serialization-converter + okhttp | 2.11.0 / 1.0.0 / 4.12.0 | 数据面网络栈 |
| coil-compose | 2.7.0 | 封面/预览图加载 |
| zxing-android-embedded | 4.3.0 | FR7.1 扫码配对 |
| compose-richtext（commonmark + ui-material3） | 1.0.0-alpha02 | markdown 正文渲染 |
| 测试：junit 4.13.2 / kotlinx-coroutines-test 1.9.0 / mockwebserver 4.12.0 | | 契约测试桩网络面 |

## npm 依赖（extractor/package.json）
| 包 | 约束 | 用途 |
|---|---|---|
| @mozilla/readability | ^0.6.0 | 正文打分提取（生产） |
| turndown | ^7.2.5（+@types/turndown ^5.0.6） | HTML→markdown（生产） |
| typescript | ^5.9.2 | 门 A′ tsc --noEmit |
| vitest + @vitest/coverage-v8 | ^5.0.5 | 门 A″ 测试（jsdom 环境，content/ 覆盖率 lines ≥80） |
| rolldown | ^1.2.16 | 打 IIFE bundle |
| prettier | ^3.9.10 | 门 C 格式检查（extractor 目录内） |
| jsdom | ^30.1.3 | 测试 DOM 环境 |

## 构建/发布工具链
- XcodeGen（project.yml → Curator.xcodeproj，唯一事实来源）
- xcodebuild（archive Release / test Debug + 覆盖率）、codesign（统一的苹果开发证书，经 `.kit/sign.sh`，App Group entitlement 下构建期 CODE_SIGNING_ALLOWED=NO、发布期手签补回）、hdiutil（DMG UDZO，keep-last 轮换）
- swiftformat（.swiftformat：swift 6.0/indent 4）+ swiftlint（.swiftlint.yml 白名单三目录 + 存量校准）
- Gradle wrapper 8.14.3（android/，独立于 build.sh 流水线；debug APK 走 `./gradlew assembleDebug`，JDK 17）
- 版本取值：版本 = 最后 git tag（当前 v0.2.0）；build = `git rev-list --count HEAD`（39）

## 关键常量（跨进程/跨端契约值）
- 回环写面固定端口 43180（ChannelConstants.fixedPort）；tailnet 读面固定端口 43181（RemoteReadServer.fixedPort）；两服务彼此独立
- App Group `group.dev.curator.channels`；QR 配对载荷 `{v:1, host, port, token}`
- bundle id：dev.curator.Curator / dev.curator.Curator.ShareExtension；Android applicationId `dev.curator.reader`
- 主 app 非沙盒、扩展沙盒 + network.client；Android 明文 http 仅对 100.x 私网段（usesCleartextTraffic）
- 资料库默认根 `~/Curator`（UserDefaults `wikiRootPath` 可改）；远程只读开关 `remoteRead.enabled`（默认关）
