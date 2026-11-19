# API Documentation — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）
> 注：现网 MCP 工具为 **10 个**（brief 所写 8 个为旧口径；`propose_move`/`about` 为后增）。

## 1. MCP 工具面（stdio JSON-RPC 2.0，经 `Curator --mcp` 转发）

宿主：`WikiMCPServer`（应用进程内，挂 `/mcp`）。协议双代际：现代 `2026-07-28`（`params._meta` 带 `io.modelcontextprotocol/protocolVersion` + `clientCapabilities`，结果带 `resultType: "complete"`，列表带 `ttlMs`/`cacheScope` 缓存提示）；旧代际 `2025-11-25`（initialize 握手）。stdin 每行一条；通知不回。serverName `curator` / serverVersion `0.1.0`。

工具清单与签名（`Curator/MCP/WikiMCPToolDefinitions.swift` + `WikiMCPTools.swift`）：

| # | 工具 | 参数（inputSchema） | 返回（markdown 文本） | 错误前缀 |
|---|---|---|---|---|
| 1 | `search` | `query: string`（必填）；`limit: int` 1–100 默认 20 | 命中列表：`- \`id\` · path · **标题** — 摘要（词:字段 · 总分）`，多词 AND 加权 标题100/标签60/链接40/描述30/正文10 | `invalid_params` |
| 2 | `tree` | 无 | 目录树（每目录含子目录计数）+ `_inbox/` 待整理计数 | — |
| 3 | `list_inbox` | 无 | 待整理清单（id/标题/链接，上限 200 行） | — |
| 4 | `get` | `id: string`（必填，8 位小写 hex） | 条目完整原始 markdown（frontmatter+正文） | `invalid_id` / `not_found` / `io_error` |
| 5 | `create` | `url?: string`（http(s) 或裸域名自动补 https）；`title?: string`（url 缺省时必填）；`tags?: [string]`；`description?: string`；`body?: string`；`cover?: string`（http(s) 图片地址） | 已收下 → path + id + frontmatter 预览（degraded 附提示）；已在库 → 不重复创建 | `invalid_params`（含 cover 校验）/ `io_error`；404/410 拒收 |
| 6 | `update` | `id`（必填）；`title?`；`description?`（空串清除）；`tags?`（整表替换）；`starred?: bool`；`status?: string`（wants/tried/using/abandoned，空串清除）；`note?`；`url?`（不改 id）；`cover?`（空串清除） | 已更新 + 变更字段列表 + frontmatter 预览 | `invalid_params` / `invalid_id` / `invalid_status` / `not_found` / `io_error` |
| 7 | `move` | `id`、`dest_dir: string`（必填；相对根，可含中文；**唯一允许建目录的口子**；拒绝绝对路径与 `..`） | 已归位 → 新 path | `invalid_params` / `invalid_id` / `not_found` / `io_error` |
| 8 | `propose_move` | `id`、`dest_dir`、`reason: string`（必填） | 已提交建议 + 待确认计数（不动文件，人拍板） | 同上 |
| 9 | `about` | 无 | 整理手册（AgentManual.aboutMarkdown：list_inbox → get → move/propose_move 流程与硬约定） | — |
| 10 | `delete` | `id`（必填） | 已移入废纸篓（可恢复） | 同上 |

`id` 规范：8 位小写 hex，= canonicalKey 的 SHA256 前 4 字节；canonicalKey = `URLNormalizer.key(url)`（去协议/www/尾斜杠/.git、小写）或 `manual/<type>/<小写标题>`。

## 2. CaptureServer 回环 HTTP 端点（127.0.0.1:随机端口）

`Curator/CaptureChannels/CaptureServer.swift`。生命周期：随应用启动（测试宿主/`--curator-*` 不占端口）、退出即失效（channel.json 删除）；绑定重试上限 3 次，耗尽 degraded 不阻断主应用。

| 端点 | 鉴权 | 请求 | 响应 | 语义 |
|---|---|---|---|---|
| `GET /health` | 主 token **或** 配对码 | — | `200 text/plain "ok"` / `401` | 配对探测与通道健康 |
| `POST /capture` | 主 token **或** 配对码 | `multipart/form-data`：`payload` 部件（JSON，≤1MB）+ 可选 `image` 部件（≤10MB，超限 413 先回再断连）；`Content-Length` 总闸 ~11MB | `200 {"outcome":"created\|existing","item":{canonicalKey,type,title,url}}` / `400` / `401` / `413` / `500`（5s 硬预算超期或编排异常；「500 但已入库」是合法终态） | 扩展/分享收录 |
| `POST /mcp` | **仅主 token**（配对码过总闸也在此被拒，401 同构） | 原样 JSON-RPC 行（≤4MB） | `200` JSON 回包 / `204`（通知无回包）/ `401` / `404`（mcpHandler 未挂） | MCP 转发进程入口 |

鉴权细节：`X-Curator-Token` 头；比对用 SHA-256 摘定域 XOR 折叠的**恒定时间比较**（BR3.5）；主 token 每次 start 轮换（SecRandom 32B hex），配对码只随用户重置轮换。凭据落盘：`channel.json`（App Support/Curator 主端点 + App Group 镜像，0600）与 `pair.json`（App Group，0600）。

payload 部件 JSON 形状（`CapturePayloadWire`）：`source: "url"|"imageData"|"name"`、`value: string`、`suggestedType?`、`note?`、`tags?: [string]`、`comboItems?`、`purpose?`、`body?`、`title?`、`favicon?`（base64）。未知部件忽略留痕（前向兼容）。

## 3. 关键 Swift 协议（内部 API 面）

| 协议 | 位置 | 签名要点 | 消费方 |
|---|---|---|---|
| `WikiCaptureSubmitting` | Wiki/WikiCaptureService.swift | `submit(_ payload: CapturePayload) async throws -> WikiCaptureOutcome`（.created/.existing） | CaptureServer、QuickCapture、拖拽 |
| `MetadataFetching` | Capture/MetadataFetcher.swift | `fetch(_ url: URL) async throws -> FetchedMetadata`（title 必有；siteName/faviconData/description/body 可缺席） | WikiCaptureService（测试注桩） |
| `CaptureLogging` / `ItemStoreLogging` | Capture/MetadataFetcher.swift · Support/PulseLog.swift | `recordFailure(_ operation: String, error: any Error)`；生产实现 PulseCaptureLog/PulseItemLog → Pulse LoggerStore | 通道/数据层旁路留痕 |
| `PreviewPageFetching` | Support/PreviewImageResolver.swift | `previewImageURL(for page: URL) async throws -> URL?`；实现 PreviewPageFetcher（离主线程 GET） | PreviewImageResolver |
| `LinkOpening` | Views/Wiki/LinkOpener.swift | `open(_ url: URL) -> Bool` / `copy(_ text: String)`；实现 WorkspaceLinkOpener；@Entry 环境注入 | 详情/右键/↩ |
| `ImageStoring` / `ImageReading` | CaptureChannels/ImageStore.swift | `store(bytes, suggestedExt) throws -> String` / `resolve / thumbnailFileURL / libraryLocation` | 旧图库路径与导出 |
| `ItemStoring` & `UserMarking`（= LibraryCorePort） | Ports/LibraryCorePort.swift | `find/upsert/update/snapshot` + `mark(key, change)` | 旧 SwiftData 契约（迁移层） |
| `LegacyStateSourcing` / `ItemDraftSourcing` | Migration/ | 旧库只读投影 / draft 构造唯一授权入口 | MigrationRunner |

## 4. 启动参数与共享文件契约

- `Curator --mcp`：stdio 转发进程（不建 UI、不占端口、不注册热键）；120s 单请求上限。
- `--curator-dump-stats` / `--curator-autoquit` / `--curator-open-capture` / `--curator-export-wiki [--curator-wiki-root=<path>]`：冒烟自检与一次性导出；任何 `--curator-*` 判定为测试启动（不占端口不注册热键）。
- `channel.json`：`{port, token, pid}`；读侧现读不缓存，解码失败与缺失同义（appNotRunning）。
- `pair.json`：`{token}`；配对串展示形态 `host:port:token`。
- `pending-moves.jsonl`：每行一个 `Proposal{id, destDir, reason, proposedAt}`（ISO8601），原子重写。
- UserDefaults 键：`wikiRootPath`（资料库根）、`curator.capture-hotkey.{keyCode,modifiers,title}`、`design.density`、`wiki.layout`、`migration.completed.v1`/`migration.completedAt.v1`。
- 磁盘布局：资料库根默认 `~/Curator/`（`_inbox/`、`images/`、主题目录）；缓存 `~/Library/Caches/Curator/{logos,preview-urls}/`；App Support `~/Library/Application Support/Curator/`（channel.json、pending-moves.jsonl、MigrationReport.json、旧 CuratorLibrary.sqlite）。

## 5. 浏览器扩展对内 API（extension/core）

- `submitCapture(config, payload, image?, deps?) -> {ok:true, outcome} | {ok:false, reason: timeout|unauthorized|serverError|unreachable}`：2s 客户端窗口，回环目的地断言（`assertInternalDestination`）。
- `parsePairingString(raw) -> PairingConfig|null`（`host:port:token` 或 JSON）；`checkHealth(config) -> 'ok'|'unauthorized'|'unreachable'`。
- `extractArticle(doc) -> {title, body, faviconUrl}|null`（Readability，<64 字符正文判无）；`withExtractionGuard(work, 3000ms)`。
- `popupState.ts`：纯状态机 `initialPopupState/reduce(PopupState, PopupEvent)`。
- 唯一出网豁免：`faviconToDataUrl`（FETCH_EXEMPTIONS 单条目）。
