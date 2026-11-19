# Component Inventory — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）
> 组件名与 reverse-engineering-timestamp.md 的 `analyzed.components` 逐一对应。

## CuratorApp（组合根与菜单/启动参数）
- **位置**：`Curator/App/CuratorApp.swift`（265 行）
- **职责**：装配全部 @State 服务（library/captureService/hotkeyCenter/pairTokenStore/captureServer/quickCapture/panel）；`--mcp` 早退到转发端；菜单栏（收录 ⌘⇧C / 搜索 ⌘F / 条目菜单）；启动参数处理（dump-stats/autoquit/open-capture/export-wiki）；测试启动判定（不占端口不注册热键）；willTerminate 停通道。
- **依赖**：WikiLibrary、WikiCaptureService、CaptureServer、WikiMCPServer、GlobalHotkeyCenter、QuickCaptureCenter、QuickCapturePanelController、PairTokenStore、ChannelDirectoryStore。

## MainWindowPresenter
- **位置**：`Curator/App/CuratorApp.swift` 内
- **职责**：热键/已在库揭示时激活应用并置前/重开主窗口（activate 注入位可单测）。同文件死代码 `AppModel.swift`（LibrarySection/LibraryQuery）无引用（见 code-quality-assessment.md）。
- **依赖**：AppKit。

## WikiLibrary
- **位置**：`Curator/Wiki/WikiLibrary.swift`（311 行）
- **职责**：文件树资料库运行时（@Observable @MainActor）：items/failures/hasLoaded/version；refresh（DirectoryFingerprint 指纹短路）；filtered/tree/topTags 记忆化；全套写（create/update/toggleStar/move/proposeMove/delete/patch/setStatus/adoptProposal）；rawText 供 MCP get；root 存 UserDefaults。
- **依赖**：FileStore、PendingProposalStore、WikiQuery、WikiTree、DirectoryFingerprint、WikiItem/WikiID。

## FileStore
- **位置**：`Curator/Wiki/FileStore.swift`（206 行，nonisolated）
- **职责**：唯一写盘面：scan（.md 全量→FrontmatterCodec）、create/update/move（原子写 Data.atomic 同卷 tmp+rename；move 是唯一建目录通道）、delete=trashItem、importImage(Byte)s（扩展名白名单）、safeURL 拒绝绝对路径与 `..`。
- **依赖**：FrontmatterCodec、WikiSlug、WikiItem。

## FrontmatterCodec
- **位置**：`Curator/Wiki/FrontmatterCodec.swift`（389 行，nonisolated enum）
- **职责**：md ⇄ WikiItem 编解码。YAML 子集（顶层标量/流式列表/块式列表/字面块/引号）；未知键整段原样保留（FrontmatterExtra）回写；日期三格式兼容（分数秒 ISO8601/ISO8601/yyyy-MM-dd）。
- **依赖**：WikiItem、ItemStatus、WikiSource、ItemType。

## WikiItem（值模型与 WikiID/WikiSlug）
- **位置**：`Curator/Wiki/WikiItem.swift`（185 行）
- **职责**：条目值类型（id/title/url/site/type/tags/starred/created/source/description/image/cover/combo/note/status/body/path/extra）；canonicalKey 推导；WikiID（SHA256 前 4 字节→8 hex）；WikiSlug（标题→文件名片段，保留 a-z0-9 与 CJK，截 40）。
- **依赖**：URLNormalizer、CryptoKit、ItemType。

## WikiQuery
- **位置**：`Curator/Wiki/WikiQuery.swift`（227 行，nonisolated enum）
- **职责**：查询纯函数：Scope（all/starred/inbox/directory/tag 含子目录）、多词 AND 加权搜索（title100/tag60/url40/description30/body10）、topTags/tagCounts、TimeBand 时间分节（今天/昨天/过去 7 天/30 天/按月/按年，备忘录口径）。
- **依赖**：WikiItem。

## WikiTree
- **位置**：`Curator/Wiki/WikiTree.swift`（62 行）
- **职责**：条目路径→目录树（`_inbox` 与根直放不入树；count 含子目录）。
- **依赖**：WikiItem。

## WikiCaptureService
- **位置**：`Curator/Wiki/WikiCaptureService.swift`（149 行，@Observable @MainActor）
- **职责**：收录编排端口实现：infer→canonicalKey 判重→（url）MetadataFetcher 抓元数据（og 只补空缺；favicon 落 LogoStore；404/410 抛 pageNotFound 拒收；其余失败 degraded）→（imageData）FileStore.importImageData→library.create(_inbox)。defaultSource 区分 manual/extension。
- **依赖**：WikiLibrary、MetadataFetching、CaptureTypeInference、WikiID、LogoStore、FileStore。

## MetadataFetcher
- **位置**：`Curator/Capture/MetadataFetcher.swift`（489 行）
- **职责**：全应用唯一出网点之一：GET-only、请求 8s/资源 15s、字节封顶（HTML 8MB/favicon 1MB/GitHub JSON 1MB/README 2MB）、重定向封顶 5、禁缓存；GitHub 仓库走 API 三连（repo 元数据+README base64+favicon），否则通用 HTML head 区声明级提取（HeadMetadataParser，无 DOM）；错误面 bodyTooLarge/httpStatus。
- **依赖**：URLSession、HeadMetadataParser、GitHubRepoDetection、CaptureLogging(PulseCaptureLog)。

## CaptureTypeInference
- **位置**：`Curator/Capture/CaptureTypeInference.swift`（43 行）
- **职责**：类型启发式纯函数：suggestedType 直传；url→视频域名表（youtube/youtu.be/**bilibili.com/b23.tv**/vimeo，本域或子域）命中 videoLink 否则 article；imageData→designImage；name→techStack。
- **依赖**：CapturePayload、ItemType。

## CapturePayload（C2 契约形状）
- **位置**：`Curator/Capture/CapturePayload.swift`（58 行）
- **职责**：收录载荷（source url/imageData/name + value/imageBytes/suggestedType/note/tags/comboItems/purpose/body/title/favicon/cover）与 CaptureError（invalidImage/internalFailure/pageNotFound）。
- **依赖**：ItemType。

## URLFixup / URLNormalizer
- **位置**：`Curator/Wiki/URLFixup.swift`、`Curator/Models/URLNormalizer.swift`
- **职责**：URLFixup——手录/剪贴板统一入口（http(s) 原样；裸域名补 https；其余 nil）；URLNormalizer——判重 key 归一（协议/www/尾斜杠/.git/小写）。
- **依赖**：Foundation 正则。

## CaptureServer
- **位置**：`Curator/CaptureChannels/CaptureServer.swift`（675 行，@MainActor）
- **职责**：通道编排层：start/stop 生命周期（token 轮换、channel.json 主端点+App Group 镜像、端口重试 3）；/capture 编排（multipart finish→payload 构造→5s 预算竞速 TransferBox→200/500）；/mcp 挂 mcpHandler；CaptureToken（SecRandom 32B）与 TokenComparison（恒定时间比对）同文件。
- **依赖**：CaptureServerEngine、MultipartParser、ChannelDirectoryStore、PairTokenStore、WikiCaptureSubmitting、HTTPResponses、CaptureLogging。

## CaptureServerEngine / Connection
- **位置**：`Curator/CaptureChannels/CaptureServer.swift` 内（Engine + Connection）
- **职责**：NWListener 网络引擎（只绑 127.0.0.1）；串行队列封闭状态；鉴权中间层（双凭据；`/mcp` 仅主 token authorizedMain）；手写 HTTP/1.1 响应（Content-Length-only，先回再断连 R-03）；Connection 单连接状态机（head→body 流式喂入；头 16KB/体 ~11MB/mcp 4MB 上限）。
- **依赖**：Network、MultipartParser、HTTPResponses。

## MultipartParser
- **位置**：`Curator/CaptureChannels/MultipartParser.swift`（290 行，nonisolated）
- **职责**：单遍流式 multipart 状态机（preamble→boundary→partHeaders→partBody→finished）；部件白名单 payload/image/ignored（未知部件忽略留痕，前向兼容）；image 10MB/payload 1MB 途中即抛；finish 归 MainActor 构造 CaptureMultipart；含 CRLF 定界防内容误判与 holdback 前缀算法。
- **依赖**：CapturePayload。

## ChannelDirectoryStore / PairTokenStore
- **位置**：`Curator/CaptureChannels/ChannelDirectoryStore.swift`（83 行）、`PairTokenStore.swift`（84 行）
- **职责**：channel.json `{port,token,pid}` 与 pair.json `{token}` 的原子写+0600+现读；App Support 主端点（自签下主应用可写）+ App Group 镜像（扩展读）；ChannelConstants（appGroupID `group.dev.curator.channels`）。
- **依赖**：FileManager。

## WikiMCPServer
- **位置**：`Curator/MCP/WikiMCPServer.swift`（288 行，@MainActor）
- **职责**：JSON-RPC 2.0 服务：双代际协议判定与校验（现代 _meta/版本协商/缓存提示 ttlMs+cacheScope——缺则 ZCode 整表拒收的线上实况在案）；initialize/server/discover/ping/tools/list/tools/call；`runAndExit()`——`--mcp` 进程 stdin 循环（后台线程逐行阻塞、semaphore 跨隔离传结果）；不可用实例兜底。
- **依赖**：WikiMCPForwarder、WikiMCPToolDefinitions、WikiMCPTools、WikiLibrary、WikiCaptureService。

## WikiMCPTools / WikiMCPToolDefinitions
- **位置**：`Curator/MCP/WikiMCPTools.swift`（420 行）、`WikiMCPToolDefinitions.swift`（153 行）
- **职责**：10 个工具实现与 JSON schema（详见 api-documentation.md）；错误前缀约定；normalizeId/truncate；cover 校验（coverURL/coverPatch——仅 http(s) 带主机，空串清除）。
- **依赖**：WikiLibrary、WikiCaptureService、WikiQuery、WikiTree、URLFixup、AgentManual、PendingProposalStore（经 library）。

## WikiMCPForwarder
- **位置**：`Curator/MCP/WikiMCPForwarder.swift`（72 行）
- **职责**：`--mcp` 转发端：读 channel.json（App Support 端）→ pid 存活探测（kill(pid,0)，EPERM 也算活）→ POST /mcp（主 token，120s）→ 200/204/appUnavailable 三态。
- **依赖**：ChannelDirectoryStore、URLSession。

## AgentManual / AgentHints
- **位置**：`Curator/MCP/AgentManual.swift`（60 行）
- **职责**：about 工具的整理手册单一来源（工作流/硬约定/路径范式）+ 写进关键工具 description 的精简规矩（协议级冗余）。

## PendingProposalStore
- **位置**：`Curator/Wiki/PendingProposalStore.swift`（84 行）
- **职责**：建议归位 JSONL 落盘（App Support/Curator/pending-moves.jsonl，原子重写、宽容读）；add/remove(id)/removeAll。
- **依赖**：Foundation。

## QuickCaptureCenter / QuickCapturePanel / WikiQuickCaptureView
- **位置**：`Curator/Views/Wiki/QuickCaptureCenter.swift`、`QuickCapturePanel.swift`、`WikiQuickCaptureView.swift`
- **职责**：快捷收录三件套：Center（isPresented/seed/focusRequest，ClipboardReader 剪贴板 URL 判定）；Panel（NSPanel nonactivating 浮在任何应用之上、Esc/失焦收起、Spotlight 定位、玻璃底）；View（单输入框、⌥↩ 连续收录、实时解释行、已在库揭示）。
- **依赖**：URLFixup、WikiCaptureService、MainWindowPresenter、Design。

## GlobalHotkeyCenter
- **位置**：`Curator/Hotkey/GlobalHotkeyCenter.swift`（192 行）
- **职责**：Carbon RegisterEventHotKey 全局热键（默认 ⌘⇧C，三预设档，UserDefaults 标量存储）；改键即重注册、失败回滚；C 回调 nonisolated 顶层函数 + MainActor.assumeIsolated。
- **依赖**：Carbon.HIToolbox、QuickCaptureCenter（经闭包）。

## WikiSceneView（场景与键盘层）
- **位置**：`Curator/Views/Wiki/WikiSceneView.swift`（304 行）
- **职责**：主界面唯一形态：列表（三栏 NavigationSplitView）/网格（两栏+右侧浮层详情）切换；系统 searchable；拖拽收录；场景级 NSEvent monitor（↑↓←→/↩/Esc，文本编辑与系统 List 焦点放行）；首帧 150ms 后 refresh + WebView 预热；MainWindowReporter 弱引用登记。**头注释「2s 轮询」为陈旧描述**（现网无任何 Timer）。
- **依赖**：WikiLibrary、WikiCaptureService、QuickCaptureCenter、WikiDropSupport、Design、MarkdownWebViewPool。

## WikiListView
- **位置**：`Curator/Views/Wiki/WikiListView.swift`（814 行）
- **职责**：三栏中栏：系统 List（NSTableView 行回收）+ 卡片行 + 吸顶时间分节（macOS 26 safeAreaBar）；失败横幅与重试；删除确认；右缘滚动条留位。
- **依赖**：WikiLibrary、WikiQuery、Design、SiteLogoView。

## WikiGridView / WikiGridCard
- **位置**：`Curator/Views/Wiki/WikiGridView.swift`（299 行）、`WikiGridCard.swift`（247 行）
- **职责**：网格模式：LazyVGrid adaptive 列 + 时间分节 + safeAreaBar 当前分节栏；列数量测交给场景键盘层；卡片（预览图/两行标题/两行摘要/站点脚行/状态 LED/星标，Equatable 只重算新旧两张）；LinkPreviewImage（KFImage+Downsampling+PreviewURLMemo）；详情浮层开关与条目动作工具栏。
- **依赖**：WikiLibrary、WikiQuery、PreviewSource、PreviewImageResolver、Kingfisher、SiteLogoView、Design。

## WikiDetailView
- **位置**：`Curator/Views/Wiki/WikiDetailView.swift`（649 行）
- **职责**：右栏/浮层详情：面包屑+meta→标题→状态分段→正文；编辑模式（标题/描述/标签/笔记/正文，400ms 防抖 patch + 离开 flush）；滚动收页头；列表/网格两形态共用（环境键 showsCaptureButton/detailEditing/detailInFloatingPanel）。
- **依赖**：WikiLibrary、MarkdownBodyView、Design、ItemActionsToolbar。

## MarkdownHTML / MarkdownBodyView（WKWebView 渲染层）
- **位置**：`Curator/Views/Wiki/MarkdownHTML.swift`（271 行）、`MarkdownBodyView.swift`（223 行）
- **职责**：cmark-gfm（table/strikethrough/autolink/tasklist/tagfilter）→HTML；GitHub raw 基准相对路径锚定与 blob 页换算；CSP `default-src 'none'; img-src …; style-src 'unsafe-inline'`；量高脚本（ResizeObserver→messageHandlers）；导航裁决（点链交系统浏览器）；WKWebView 复用池（maxIdle 2+prewarm）+ HeightMessageRelay。
- **依赖**：swift-cmark、WebKit、GitHubRepoDetection、Design（主题 CSS 变量）。

## WikiSidebarView / PendingConfirmSheet
- **位置**：`Curator/Views/Wiki/WikiSidebarView.swift`（346 行）、`PendingConfirmSheet.swift`（220 行）
- **职责**：侧栏（系统 sidebar List：全部/星标/待整理/待确认+目录树平铺+高频标签，badge 计数，悬停折叠箭头）；待确认清单 sheet（逐条采纳/否决/全部采纳）。
- **依赖**：WikiLibrary、WikiTree、PendingProposalStore（经 library）、Design。

## SiteLogoView / LogoStore
- **位置**：`Curator/Views/Wiki/SiteLogoView.swift`（109 行）、`Curator/Support/LogoStore.swift`（133 行）
- **职责**：站点图标：磁盘缓存 Caches/Curator/logos/<host>.<ext>（魔数嗅探白名单、最小 64B）；惰性补抓同域 /favicon.ico（会话内每 host 一次）；SiteLogoImageCache（NSCache+misses）；字母芯片兜底。
- **依赖**：URLSession（ephemeral）。

## PreviewImageResolver / PreviewPageFetcher
- **位置**：`Curator/Support/PreviewImageResolver.swift`（191 行）
- **职责**：页面→预览图地址解析（actor）：磁盘记录 Caches/Curator/preview-urls/<sha256>（空文件=7 天负缓存）；同页 in-flight 合并；并发闸门 ≤4；排队可取消（滚出屏不再出网）；PreviewSource 优先级 file>cover>page；PreviewPageFetcher（离主线程 GET-only 8s/15s 4MB）。
- **依赖**：HeadMetadataParser、URLSession。

## Design（设计令牌）
- **位置**：`Curator/Theme/Design.swift`（638 行）
- **职责**：样式单一来源：Palette（浅深双套动态色+PairValues）、Font/Spacing/Radius/Metrics/Motion、Density（compact/regular 驱动行高间距）、scrollerGutter 滚动条留位（DESIGN.md 硬规则）；MarkdownHTML 主题 CSS 从这里取值。
- **依赖**：AppKit/SwiftUI。

## SettingsView / SettingsPanes
- **位置**：`Curator/Views/SettingsView.swift`（97 行）、`SettingsPanes.swift`（175 行）
- **职责**：系统设置式四分栏（外观密度/资料库根切换/收录热键/MCP 配对说明）。配对 UI 已随裸骨架退役，ExtensionPairingModel 保留可单测。
- **依赖**：WikiLibrary、GlobalHotkeyCenter、ExtensionPairingModel、Design。

## ShareExtension（ShareViewController / ShareSubmission / ShareFailureReason）
- **位置**：`ShareExtension/`（5 文件；ShareSubmission+ShareFailureReason 共源编入主应用 target）
- **职责**：分享菜单入口：AppKit 极简 320×140（标题+类型预览+Capture；成功 ✓ 自动关）；单次提交（现读目录→multipart→回环 POST 5s）；四态失败映射（appNotRunning/channelUnreachable/serverRejected/invalidItem）+「打开 Curator」出口；载荷转换 URL>图片>文本。
- **依赖**：CapturePayload、CaptureTypeInference、ChannelDirectoryStore、ItemType/LibraryItem/UserMark/ProjectStatus/URLNormalizer（共源）。

## 浏览器扩展 extension/（WXT MV3）
- **位置**：`extension/`（core/ 4 + content/ 1 + entrypoints/ 4 + tests/ 5，TS ~757 行入口+核心）
- **职责**：一键收录当前页（popup 状态机 300ms 预算）、右键三菜单（页面/图片/链接）、Readability 正文提取（3s guard、<64 字符降级）、配对（host:port:token 解析 + /health 校验 + chrome.storage 持久化）；回环唯一出网 + favicon-dataURL 唯一豁免；类型推断为展示镜像不回传。
- **依赖**：@mozilla/readability、wxt、chrome.* API。

## 旧架构遗留层（SwiftData/迁移/日报解析）
- **位置**：`Curator/Stores/`（ItemStore/LibraryStore/UserStateStore/DirectoryWatcher）、`Curator/Models/LibraryItem.swift`（@Model）、`Curator/Parsing/DailyReportParser.swift`、`Curator/Ports/`、`Curator/Migration/`（8 文件）、`Curator/Wiki/WikiExporter.swift`
- **职责**：SwiftData 时代遗留：现役消费点仅 `--curator-export-wiki`（WikiExporter→ItemStore→文件树一次性导出）与 ShareExtension 共源类型；Migration 层为 md 日报+旧状态库→SwiftData 的 u6 迁移器（已闭环）；LibraryStore/Project/DailyReportParser 为三本手册日报解析（v0 起源功能）。
- **依赖**：SwiftData、ProjectState/UserMark/ItemDraft、URLNormalizer。
