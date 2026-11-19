# Code Structure — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）

## 目录组织

```
Curator/                         # 仓库根
├── project.yml                  # XcodeGen 工程声明（唯一工程真相，Curator.xcodeproj 是生成物）
├── build.sh                     # 本地发布流水线（门禁→archive→手签→DMG→安装→冒烟）
├── .swiftlint.yml / .swiftformat# Swift 质量链配置
├── .mcp.json                    # 开发期 MCP 服务（context7/aws 等，非产品面）
├── AGENTS.md                    # 仓库工作规则（测试纪律：不明确说跑就不跑）
├── DESIGN.md                    # 设计规范 v6 + 滚动条留位硬规则
├── AGENT-FLOW-SKELETON.md       # 开发流程骨架（五门 checklist）
├── Curator/                     # 主应用源码（72 个 .swift，~12.9k 行）
│   ├── App/                     # 组合根（CuratorApp / AppModel / MainWindowPresenter）
│   ├── Wiki/                    # 文件树领域核心（11 文件：FileStore→WikiLibrary→视图）
│   ├── Capture/                 # 收录契约与元数据抓取（C2 契约形状在此）
│   ├── CaptureChannels/         # 回环 HTTP 通道（引擎/解析/凭据/配对）
│   ├── MCP/                     # MCP 服务面（server/tools/definitions/forwarder/manual）
│   ├── Models/                  # 条目模型（现役 WikiItem 相关 + 旧 SwiftData LibraryItem）
│   ├── Views/ + Views/Wiki/     # SwiftUI 界面（18 文件）
│   ├── Stores/ Ports/ Parsing/ Migration/  # 旧 SwiftData 架构遗留层
│   ├── Support/                 # PreviewImageResolver / LogoStore / PulseLog
│   ├── Hotkey/                  # Carbon 全局热键
│   └── Theme/                   # Design.swift 设计令牌单一来源
├── ShareExtension/              # 分享扩展（5 文件；2 文件共源编入主应用供单测）
├── extension/                   # 浏览器扩展（WXT MV3, TypeScript, npm 子包）
│   ├── core/                    # 纯逻辑（captureClient/pairing/popupState/typeInference）
│   ├── content/                 # Readability 正文提取器
│   ├── entrypoints/             # background(service worker)/popup/options/extractor
│   └── tests/                   # vitest（5 文件 49 用例）
├── CuratorTests/                # 单元测试（30 文件 251 用例 + Fixtures/ 5 个 md）
├── CuratorUITests/              # XCUI 可访问性 audit（2 文件 6 用例）
├── design/                      # 设计过程档案（线稿/tokens/竞品分析/需求稿，非源码）
└── aidlc/ .claude/ .zcode/ ...  # AI-DLC 工作区与工具（扫描跳过）
```

## 文件分类（按 code-analysis-guide 口径）

| 分类 | 位置 | 说明 |
|---|---|---|
| Model/Entity | `Wiki/WikiItem.swift`、`Models/*`、`CaptureChannels/ChannelDirectoryStore.swift`（值对象部分） | WikiItem 纯值类型；LibraryItem 为旧 @Model |
| Service/UseCase | `Wiki/WikiLibrary.swift`、`Wiki/WikiCaptureService.swift`、`MCP/WikiMCPTools.swift`、`Capture/MetadataFetcher.swift`、`Migration/MigrationRunner.swift` | 领域编排，全部 @MainActor @Observable 或显式隔离 |
| Repository/DAO | `Wiki/FileStore.swift`、`Wiki/PendingProposalStore.swift`、`CaptureChannels/ChannelDirectoryStore.swift`、`CaptureChannels/PairTokenStore.swift`、`Stores/ItemStore.swift`(旧) | 唯一写盘面；原子写/0600/废纸篓语义统一 |
| Controller/Handler | `CaptureChannels/CaptureServer.swift`、`MCP/WikiMCPServer.swift`、`ShareExtension/ShareViewController.swift`、`extension/entrypoints/background.ts` | 请求路由/协议处理 |
| Middleware | `CaptureChannels/MultipartParser.swift`、`WikiMCPForwarder.swift`、TokenComparison/HTTPResponses（CaptureServer.swift 内） | 鉴权/解析/转发中间层 |
| Utility/Helper | `Wiki/URLFixup.swift`、`Models/URLNormalizer.swift`、`Wiki/DirectoryFingerprint.swift`、`Support/*` | 纯函数与缓存 |
| Configuration | `App/CuratorApp.swift`（组合根）、`Theme/Design.swift`、`project.yml`、`build.sh` | 装配/令牌/构建 |
| Test | `CuratorTests/`、`CuratorUITests/`、`extension/tests/` | 见 code-quality-assessment.md |
| Static/Asset | `Assets.xcassets`、`AppIcon.icns`、`extension/entrypoints/*/popup.css` | 极少量 |

## 代码模式（实测归纳）

### 1. enum 命名空间 + static 纯函数（无例子的类型一律 enum）

工具/纯逻辑零状态的类型全部用 `enum` 防实例化，是全库最一致的约定：

- `FrontmatterCodec`、`WikiQuery`、`WikiTree`、`WikiID`、`WikiSlug`、`URLFixup`、`URLNormalizer`、`CaptureTypeInference`、`MarkdownHTML`、`HeadMetadataParser`、`GitHubRepoDetection`、`DirectoryFingerprint`、`AgentManual`、`WikiMCPTools`、`WikiMCPToolDefinitions`、`TokenComparison`、`HTTPResponses`、`CaptureToken`、`WikiExporter`、`LibraryItemValidation`、`ShareFailureMapping`、`LibraryBuilder`、`DailyReportParser`、`ClipboardReader`。

### 2. @Observable + @MainActor 状态对象，环境注入

Swift 6 默认 MainActor 隔离下，状态面一律 `@Observable @MainActor final class`，经 `.environment()` 注入视图树：`WikiLibrary`、`WikiCaptureService`、`QuickCaptureCenter`、`MainWindowPresenter`、`GlobalHotkeyCenter`、`ExtensionPairingModel`、`CaptureServer`。纯 IO / 跨线程类显式 `nonisolated`（FileStore、ChannelDirectoryStore、PairTokenStore、PendingProposalStore、LogoStore、MultipartParser）或 actor（PreviewImageResolver）。

### 3. 中文「为什么」注释 = 决策档案

几乎每个非平凡决策的注释都写明**为什么 + 依据编号 + 日期/用户裁决**，例如：

- `FileStore`：「删除=移入废纸篓（FileManager.trashItem，可逆）」
- `WikiLibrary.refresh`：「stat-only 指纹：无文件变化整跳——否则每 2s 全量解析 761 个 md，点击被它堵住」
- `CuratorApp`：「测试宿主不占端口」「退出即失效（BR3.4）」
- `project.yml`：「为什么 CODE_SIGNING_ALLOWED=NO：App Group entitlement 会被 Xcode 27 的 GatherProvisioningInputs 判定需 provisioning profile…」
- 依据体系：BR（业务规则）/ NFR / ADR / fd / nfr-design / AC 编号 + 「2026-11-XX 用户裁决」——注释即微型 ADR。

### 4. 契约编号注释（u1-u7 单元划分痕迹）

早期按单元（u1 library-core / u2 capture / u3 channel / u4 UI / u5 / u6 migration / u7 extension）开发，代码里保留 `契约 C1/C2/C4`、`W1-W5`、`T5/T6/T7` 等接缝标注；协议位（`WikiCaptureSubmitting`、`MetadataFetching`、`ItemDraftSourcing`、`FetchDeps` in TS）作为测试注入接缝。

### 5. 性能注释带实测数据

注释里写实测数字与日期：「单次 30–90ms（web 进程字体登记）」「首点 ~80ms」「~500KB 页面全量下载需 ~4s（2026-11-04 实测）」——优化皆可追溯。

### 6. 记忆化 + 版本计数

`WikiLibrary` 用 `version: UInt64` 驱动 `filtered`/`tree`/`topTags` 三组 memo；`.equatable()` 视图（WikiGridCard/WikiListView 行卡）配合 List/LazyVGrid 控制重算面。

### 7. 错误前缀约定（agent 自愈面）

MCP 工具错误文本统一前缀：`not_found:` / `invalid_id:` / `invalid_params:` / `io_error:` / `invalid_status:`（`WikiMCPTools.call` 注释在案）。

### 8. Swift/TS 双侧镜像 + pinning 测试

`extension/core/typeInference.ts` 是 `CaptureTypeInference` 的 TS 忠实复刻（含同一份视频域名表），注释声明「drift-free via pinned tests」——展示型推导不回传 suggestedType，服务端推导保持权威。

## 依赖方向（包内）

- `Views/*` → `WikiLibrary` / `WikiCaptureService` / `QuickCaptureCenter` / Design / Support（严格单向，视图不碰 FileStore）
- `WikiCaptureService` → `WikiLibrary` + `MetadataFetching`（协议注入）
- `WikiLibrary` → `FileStore` + `PendingProposalStore` + `WikiQuery`/`WikiTree`（纯函数）
- `FileStore` → `FrontmatterCodec` + `WikiSlug`
- `CaptureServer` → `WikiCaptureSubmitting`（协议）+ Engine + 目录/凭据 store
- `WikiMCPServer`/`WikiMCPTools` → `WikiLibrary` + `WikiCaptureService` + `URLFixup`
- 旧层（Stores/Migration/Parsing/Models-LibraryItem）只被 `--curator-export-wiki` 路径与 ShareExtension 共源引用，不进新链路
- 无循环依赖（同文件共置的互逆类型除外，如 CaptureServer ↔ Connection 弱引用）

> 完整组件清单与职责见 component-inventory.md；依赖版本见 dependencies.md。
