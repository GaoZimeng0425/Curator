# Technology Stack — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）

## 语言与运行时

| 项 | 版本/取值 | 证据 |
|---|---|---|
| Swift | 6.0（SWIFT_VERSION），严格并发：`SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`、`SWIFT_APPROACHABLE_CONCURRENCY=YES` | project.yml |
| 部署目标 | macOS 15.0（LSMinimumSystemVersion 同步）；代码按 macOS 26 API 分支（`if #available(macOS 26.0, *)`：safeAreaBar/ToolbarSpacer/glassEffect/.glassProminent/Liquid Glass） | project.yml、WikiListView/WikiGridView/QuickCapturePanel |
| TypeScript | ^5.9.2（`tsc --noEmit` 进 build 门） | extension/package.json |
| UI 框架 | SwiftUI（@Observable/Observation、NavigationSplitView、@Entry 环境键）+ AppKit 桥（NSPanel/NSEvent monitor/NSViewRepresentable/Cocoa 拖拽） | Views/* |
| 并发原语 | actor（PreviewImageResolver）、nonisolated 纯函数层、串行队列封闭状态（CaptureServerEngine）、DispatchSemaphore 跨隔离传值、withThrowingTaskGroup 预算竞速 | 各层 |
| 网络栈 | Network.framework（NWListener/NWConnection，requiredLocalEndpoint 回环）+ URLSession（ephemeral 会话工厂） | CaptureServer、MetadataFetcher |
| 渲染 | WKWebView（内容 JS 关闭、CSP、量高脚本、复用池）+ cmark-gfm | MarkdownHTML/MarkdownBodyView |
| 旧持久化（遗留） | SwiftData（@Model LibraryItem/UserMark/ProjectState；ModelContainer/ModelContext，仅 `--curator-export-wiki` 与迁移路径在用） | Stores/、Models/ |
| 系统集成 | Carbon HIToolbox（全局热键）、UniformTypeIdentifiers（拖拽/分享）、CryptoKit（SHA256 id/指纹/恒定时间比对）、Security（SecRandomCopyBytes token）、ImageIO（缩略图/魔数）、App Group（group.dev.curator.channels） | 各文件 |
| 测试 | XCTest（单测 251 用例 + XCUI audit 6 用例）、Vitest ^5.0.5（扩展 49 用例，jsdom） | CuratorTests/、extension/ |

## 外部依赖（SPM，Package.resolved 锁定）

| 包 | 版本 | 引入理由（project.yml 注释在案） | 用途 |
|---|---|---|---|
| Kingfisher | 8.13.0（from 8.0.0） | 网格卡片图片 | KFImage 下载/DownsamplingImageProcessor 缩图/内存+磁盘缓存/淡入 |
| Pulse | 1.1.0（products: Pulse + PulseUI） | 数据层错误应用内可翻的结构化留痕（nfr-design Q2），零网络（NFR7.1） | LoggerStore.storeMessage 错误留痕（PulseCaptureLog/PulseItemLog） |
| swift-cmark | 0.9.0（products: cmark-gfm + cmark-gfm-extensions） | README 混写原生 HTML，用 GitHub 同款 cmark-gfm 还原 | MarkdownHTML 渲染管线 |
| swift-log（传递） | 1.16.2 | Pulse 依赖 | — |

## 浏览器扩展依赖（npm）

| 包 | 版本 | 用途 |
|---|---|---|
| @mozilla/readability | ^0.6.0 | 正文提取（生产依赖唯一一条） |
| wxt | ^0.21.5 | MV3 构建框架（background/popup/options/内容脚本 IIFE） |
| vitest + @vitest/coverage-v8 | ^5.0.5 | 单测与覆盖率 |
| typescript / typescript-eslint | ^5.9.2 / ^8.72.1 | 类型检查 + lint |
| eslint | ^9.39.0 | 静态检查 |
| prettier | ^3.9.10 | 格式化 |
| jsdom | ^30.1.3 | Readability 测试环境 |

## 构建与工具链

| 工具 | 版本/说明 | 位置 |
|---|---|---|
| XcodeGen | project.yml → Curator.xcodeproj（工程是生成物） | project.yml |
| Xcode | 27（注释在案：GatherProvisioningInputs 对 App Group 索要 profile） | project.yml 注释 |
| SwiftFormat | .swiftformat：swiftversion 6.0、indent 4、stripunusedargs closure-only、排除 .dd/aidlc/.git/Curator.xcodeproj | .swiftformat |
| SwiftLint | included 白名单（Curator/CuratorTests/ShareExtension）；trailing_comma 关闭；force_try=warning；line_length 160/280 | .swiftlint.yml |
| 签名 | CODE_SIGNING_ALLOWED=NO 编译；发布手签 octok-dev（.appex 先签、主 app 后签，--deep --strict 校验） | project.yml、build.sh |
| 发布 | build.sh：门禁（swiftformat/prettier/swiftlint/eslint/xcodebuild test/wxt+tsc/vitest）→ archive(Release) → 导出 → codesign → DMG(keep-last) → /Applications(recreate，不误杀 --mcp 转发进程) → 冒烟 --curator-dump-stats --curator-autoquit → 重启 | build.sh |
| 版本号 | 版本=最后 git tag（回退 0.1.0）；build=commit 数 | build.sh |

## notable 技术事实

- **无远端 CI/CD**：全部门禁在本地 build.sh；发布=本地 DMG。
- **回环-only 通道**：NWListener 内核层绑定 127.0.0.1；扩展 host_permissions `http://127.0.0.1:*`；出网仅 MetadataFetcher/PreviewPageFetcher/LogoStore.ensure 三个受控点。
- **数据格式自持**：frontmatter YAML 子集自写编解码（未知键保留）；channel/pair/proposal 全部 JSON(+JSONL) 原子写；不引数据库。
- 测试宿主特殊处理：`XCTestConfigurationFilePath` 或 `--curator-*` 判定测试启动——不占端口、不注册热键（免环境红绿噪音，AGENTS.md 测试纪律在案）。
