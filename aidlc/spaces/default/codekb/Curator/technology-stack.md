# Technology Stack — Curator

## 语言与运行时
- Swift 6.0（`SWIFT_VERSION`；`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor` + `SWIFT_APPROACHABLE_CONCURRENCY`），部署目标 macOS 15.0
- TypeScript（extractor 包，target ES2022，strict；rolldown 打 IIFE platform browser）
- Bash（build.sh / scripts/build-extractor.sh）

## UI 框架
- SwiftUI（Scene/WindowGroup/Settings/NavigationSplitView；@Observable 状态对象经 .environment() 注入）
- AppKit 混用：非激活玻璃 NSPanel（快捷收录/toast）、NSEvent 本地键盘 monitor、NSOpenPanel、NSTableView/NSTextView 判定
- WebKit：WKWebView 四个隔离家族——正文渲染池（JS 关 + CSP + 导航拦截）、离屏提取器（JS 开 + nonPersistent）、B 站播放器（player.bilibili.com）、原文查看器（原页隔离实例）

## 系统框架
- Network.framework（NWListener/NWConnection，手写 HTTP/1.1 帧）
- SwiftData（仅旧代遗留：迁移源 CuratorLibrary.sqlite + ProjectState 容器）
- CryptoKit（SHA256：WikiID/token 比较折叠）、Security（SecRandomCopyBytes token）
- Carbon HIToolbox（RegisterEventHotKey 全局热键）
- ApplicationServices/AX（前台浏览器读取）、ImageIO/UniformTypeIdentifiers（图片解码与缩略图）
- Combine 仅经 NotificationCenter publisher 使用（未引第三方响应式）

## Swift Package Manager 依赖（project.yml `from:` 约束）
| 包 | 约束 | 在案解析版（team.md） | 用途 |
|---|---|---|---|
| Kingfisher | from 8.0.0 | 8.13.0 | 网格卡片图片下载/内存+磁盘缓存（KFImage） |
| Pulse / PulseUI | from 1.0.0 | 1.1.0 | 数据层错误本地留痕（storeMessage 直写；不启用网络留痕） |
| swift-cmark（cmark-gfm + cmark-gfm-extensions） | from 0.9.0 | 0.9.x | GitHub 同款 Markdown→HTML（表格/删除线/autolink/tasklist/tagfilter） |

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
- xcodebuild（archive Release / test Debug + 覆盖率）、codesign（octok-dev 自签身份，App Group entitlement 下构建期 CODE_SIGNING_ALLOWED=NO、发布期手签补回）、hdiutil（DMG UDZO，keep-last 轮换）
- swiftformat（.swiftformat：swift 6.0/indent 4）+ swiftlint（.swiftlint.yml 白名单 + 存量校准）
- 版本取值：版本 = 最后 git tag（回退 0.1.0）；build = `git rev-list --count HEAD`

## 关键常量（跨进程契约值）
- 固定回环端口 43180（ChannelConstants.fixedPort）；App Group `group.dev.curator.channels`
- bundle id：dev.curator.Curator / dev.curator.Curator.ShareExtension；主 app 非沙盒、扩展沙盒 + network.client
- 资料库默认根 `~/Curator`（UserDefaults `wikiRootPath` 可改）
