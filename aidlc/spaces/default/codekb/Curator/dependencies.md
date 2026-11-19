# Dependencies — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）

## 外部依赖

### Swift（SPM 远程，Package.resolved）

| 依赖 | 约束 | 锁定版本 | 消费 target | 消费点 |
|---|---|---|---|---|
| Kingfisher | from 8.0.0 | 8.13.0 | Curator | WikiGridCard（KFImage/DownsamplingImageProcessor/LocalFileImageDataProvider）、PreviewURLMemo |
| Pulse（Pulse + PulseUI） | from 1.0.0 | 1.1.0 | Curator | PulseCaptureLog/PulseItemLog → LoggerStore.storeMessage；PulseUI 声明引用（日志查看 UI 已随裸骨架退役，product 保留） |
| swift-cmark（cmark-gfm + cmark-gfm-extensions） | from 0.9.0 | 0.9.0 | Curator | MarkdownHTML（cmark_parser/cmark_render_html + 扩展 table/strikethrough/autolink/tasklist/tagfilter） |
| swift-log（传递，Pulse 所需） | — | 1.16.2 | — | — |

### npm（extension/ 子包）

| 依赖 | 约束 | 角色 |
|---|---|---|
| @mozilla/readability | ^0.6.0 | 运行时唯一生产依赖（正文提取） |
| wxt ^0.21.5 / typescript ^5.9.2 / typescript-eslint ^8.72.1 / eslint ^9.39.0 / prettier ^3.9.10 / vitest ^5.0.5 + @vitest/coverage-v8 / jsdom ^30.1.3 | devDependencies | 构建与质量链 |

### 系统框架（零第三方包装直用）

AppKit、SwiftUI、Observation、Network（NWListener/NWConnection）、WebKit、CryptoKit、Security（SecRandomCopyBytes）、Carbon.HIToolbox（全局热键）、UniformTypeIdentifiers、ImageIO（缩略图/魔数嗅探）、SwiftData（仅遗留层）、CloudKit 无。

### 版本健康

- 全部锁定版本与约束一致，无 major 落后；Kingfisher 8（Swift 6 并发就绪代）、Pulse 1.1、cmark 0.9 均为当前线。
- 无 lockfile 漂移风险面以外的依赖（SPM Package.resolved + npm package-lock.json 双锁）。

## 包内跨模块依赖（target 级）

```
CuratorTests ──(TEST_HOST+BUNDLE_LOADER)──▶ Curator ──embed──▶ ShareExtension(.appex)
     │                                          │
     │                                          ├─▶ Kingfisher / Pulse / swift-cmark (SPM)
     └──(共源直测 ShareExtension 进程逻辑)─────────┘
extension/（独立 npm 包，运行时仅经回环 HTTP 依赖 Curator 进程）
CuratorUITests ──(XCUIApplication 启动宿主)──▶ Curator
```

**共源（membership 编译）关系**（project.yml）：

- ShareExtension target 编入 7 个主应用文件：`Capture/CaptureTypeInference.swift`、`Capture/CapturePayload.swift`、`Models/LibraryItem.swift`、`Models/UserMark.swift`、`Models/ProjectStatus.swift`、`Models/URLNormalizer.swift`、`CaptureChannels/ChannelDirectoryStore.swift`——只拖模型/纯函数，绝不拖 UI/服务。
- Curator target 反向编入 `ShareExtension/ShareSubmission.swift` + `ShareFailureReason.swift`——扩展侧提交编排与失败态映射同时进主应用，CuratorTests 才能在单元宿主直接测扩展进程逻辑（T6/T7⑤）。

## 源码层依赖图（主要边）

- **Views/Wiki/\* →** WikiLibrary、WikiCaptureService、QuickCaptureCenter、MainWindowPresenter（环境注入）；Design（令牌）；LinkOpener、PreviewSource/PreviewImageResolver、SiteLogoView/LogoStore、MarkdownHTML/MarkdownBodyView、Kingfisher。
- **WikiCaptureService →** WikiLibrary、MetadataFetching（协议）、CaptureTypeInference、WikiID/WikiItem、LogoStore、FileStore（图片字节）。
- **WikiLibrary →** FileStore、PendingProposalStore、WikiQuery、WikiTree、DirectoryFingerprint、WikiID。
- **FileStore →** FrontmatterCodec、WikiSlug。
- **CaptureServer →** CaptureServerEngine（内聚）、MultipartParser、ChannelDirectoryStore、PairTokenStore、WikiCaptureSubmitting（协议，实现=WikiCaptureService）、HTTPResponses、CaptureLogging。
- **WikiMCPServer →** WikiMCPToolDefinitions、WikiMCPTools、WikiMCPForwarder、WikiLibrary、WikiCaptureService。
- **WikiMCPTools →** WikiLibrary、WikiCaptureService、WikiQuery、WikiTree、URLFixup、AgentManual。
- **CuratorApp →** 以上全部（组合根）；GlobalHotkeyCenter → QuickCaptureCenter（闭包）。
- **ShareExtension →** CapturePayload/CaptureTypeInference/ChannelDirectoryStore（共源文件）。
- **extension/ core →** 无外部运行时依赖（readability 在 content/）；entrypoints → core + chrome.* API。
- **遗留层 →** SwiftData、DailyReportParser、URLNormalizer；被 WikiExporter 与 MigrationRunner 消费；**新链路零依赖遗留层**。

## 循环引用

- 未发现文件级循环依赖。同文件共置的互逆关系（CaptureServer↔Connection 经 weak engine；MarkdownBodyView↔Coordinator 经池）为设计内单向持有。
- 协议注入（MetadataFetching/WikiCaptureSubmitting/LinkOpening/PreviewPageFetching/FetchDeps）消除了原本会出现的层间反向依赖。

## 运行时进程依赖

| 进程 | 依赖 | 失联行为 |
|---|---|---|
| Curator 主应用 | 无前置 | 独立可用（通道 degraded 不阻断） |
| `Curator --mcp` | channel.json + 主应用存活 | 本地不可用实例应答握手，工具调用报「Curator 未运行」 |
| ShareExtension | App Group 镜像 channel.json + 主应用 | appNotRunning 四态失败映射 +「打开 Curator」出口 |
| 浏览器扩展 | pair.json 派生的配对串 + 主应用 | unpaired/unreachable/unauthorized/timeout 五因矩阵 |
