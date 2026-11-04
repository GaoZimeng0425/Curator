# Technology Stack — Curator

## 语言与工具链

| 项 | 值 | 证据 |
|---|---|---|
| 语言 | Swift 6.0 | project.yml `SWIFT_VERSION: "6.0"` |
| 并发模型 | Swift 6 strict concurrency;app target 默认 `MainActor` 隔离(`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`)+ approachable concurrency(`SWIFT_APPROACHABLE_CONCURRENCY: YES`);测试 target 默认 `nonisolated` | project.yml:8-10、53-54 |
| 平台 | macOS 15.0+(Sequoia;LSMinimumSystemVersion 15.0) | project.yml:5-6、31 |
| UI 范式 | SwiftUI 声明式(NavigationSplitView、LazyVGrid、Settings、CommandMenu);AppKit 桥接仅限 NSWorkspace/NSColor/NSOpenPanel/DispatchSource | 全 Views/ + Stores/DirectoryWatcher |
| 构建 | XcodeGen 生成 `Curator.xcodeproj`(objectVersion 77),xcodebuild 构建;SPM 解析远程包 | project.yml、project.pbxproj 头 |
| 代码签名 | `CODE_SIGN_IDENTITY: "octok-dev"`(本地开发签名) | project.yml:12 |

## 框架(系统)

| 框架 | 用途 |
|---|---|
| SwiftUI | 全部 UI 与场景/命令系统 |
| SwiftData | `ProjectState` @Model 持久化用户状态(ModelContainer/ModelContext,autosave 关) |
| Observation | @Observable 宏(LibraryStore、UserStateStore、AppModel) |
| AppKit(桥接) | NSWorkspace 开外链、NSColor 动态色、NSOpenPanel、DispatchSource VFS 监听 |
| Foundation | 文件 IO、NSRegularExpression、UserDefaults、Date/Calendar |
| XCTest | 测试框架(20 用例) |

## 第三方库

| 库 | 版本 | 用途 |
|---|---|---|
| Kingfisher | `from: "8.0.0"`(SPM,https://github.com/onevcat/Kingfisher) | 唯一外部依赖。KFImage 加载 GitHub 头像:DownsamplingImageProcessor 降采样、fade 淡入、cancelOnDisappear、离线/无仓库回退首字母方片(仅 Components.swift 一处使用) |

## 版本与发布标识

- `CFBundleShortVersionString: 0.1.0`、`CFBundleVersion: 1`、bundle `dev.curator.Curator`、类别 `public.app-category.productivity`(project.yml:28-32 / Info.plist)
- 无包管理器清单(Package.swift/Package.resolved 不在仓库内——依赖由 XcodeGen 的 `packages:` 段声明,首次生成工程时由 SPM 解析固定)
