# API Documentation — Curator

## 回环 HTTP 通道（CaptureServer · `Curator/CaptureChannels/CaptureServer.swift`）

- **绑定**：`NWParameters.requiredLocalEndpoint = 127.0.0.1`（内核级排除对外网卡），默认固定端口 `43180`（`ChannelConstants.fixedPort`，IANA 稀疏区）；绑定失败重试 3 次后整体 degraded（通道关闭，进程内收录不受影响）。手写 HTTP/1.1 帧：仅 Content-Length 定长、无 chunked、无 keep-alive、响应后即断（Connection: close）。
- **全局准入（先于路由）**：
  - Host 头必须为 `127.0.0.1` 或 `127.0.0.1:<boundPort>`（DNS rebinding 防线，全部路由生效）；
  - 四类拒绝（Host 异常/通道头缺失/通道头错值/主 token 错误）回**同一份** 401 字节（`{"error":"unauthorized"}`，防探测）。

### GET /health
- 准入：`X-Curator: 1` 通道头（非秘密的结构性门槛：网页 form 发不出自定义头，fetch 自定义头必先 CORS 预检而本服务端不回预检）。
- 响应：200 `text/plain` 体 `ok`。

### POST /capture
- 准入：`X-Curator: 1`；`Content-Type: multipart/form-data; boundary=…`。
- 限额：头 16KB；体总量闸门 = image 10MB + payload 1MB + 4KB（超限头部即判：先回 413 再断连，体不读）；image 部件累计 10MB（喂入途中即抛）；payload 文本部件 1MB。
- 请求体（`MultipartParser` 白名单部件）：`payload`（JSON，形状 = `CapturePayloadWire`：`source`（url|imageData|name）/`value`/`suggestedType`?/`note`?/`tags`?/`comboItems`?/`purpose`?/`body`?/`title`?/`favicon`?（base64））+ `image`（可选二进制）；未知部件忽略不失败（前向兼容）。
- 编排：5s 硬预算竞速（超期取消回 500；取消不保证赶在 upsert 前，「收 500 但已入库」是合法终态）；404/410 页面拒收映射 400 语义外的业务错误（经 500 通道呈现 CaptureError）。
- 响应：200 `application/json` `{"outcome":"created"|"existing","item":{"canonicalKey","type","title","url"}}`；400 `{"error":"bad-payload"}`；413 `{"error":"payload-too-large"}`；500 `{"error":"server-error"}`。

### POST /mcp
- 准入：主 token（`X-Curator-Token` 头，与 channel.json 内 token 恒定时间比较——只守 /mcp，因其可改删整个库）。
- 限额：4MB 单条 JSON-RPC。
- 响应：200 JSON（JSON-RPC result）或 204（通知类无响应体）；服务端不装 MCP handler 时 404。

## MCP 工具面（`WikiMCPServer` + `WikiMCPTools`）

- **传输**：stdio（`Curator --mcp` 转发进程）→ 回环 POST /mcp；每行一条 JSON-RPC 2.0，id 原样回显，通知不回，全部响应一行 JSON。转发端请求超时 120s（create 会现场抓网页）。
- **双代际**：legacy `2025-11-25`（initialize 握手、无 _meta）；modern `2026-07-28`（`params._meta` 带 `io.modelcontextprotocol/protocolVersion` + `clientCapabilities`；`server/discover` 必实现；结果带 `resultType:"complete"`；tools/list 另须 `ttlMs: 3600000` + `cacheScope: "public"`，缺则对端整表拒收）。
- **方法**：initialize / server/discover / ping / tools/list / tools/call / notifications/initialized / notifications/cancelled；未知方法 -32601。
- **10 个工具**（markdown 进、markdown 出；错误文本带 `not_found:` / `invalid_id:` / `invalid_params:` / `io_error:` 前缀供 agent 自愈；id 一律 8 位小写 hex）：

| 工具 | 入参 | 语义 |
|---|---|---|
| search | query（必填）、limit 1-100（默认 20） | 多词 AND 加权搜索（标题100/标签60/链接40/描述30/正文10），created 倒序，带分值注解 |
| tree | — | 目录树（每目录条目数，含 _inbox 计数） |
| list_inbox | — | 待整理清单（id/标题/链接；截 200 条） |
| get | id | 条目完整原始 markdown（frontmatter+正文） |
| create | url?/title?（至少其一）、tags?/description?/body?/cover? | 落 _inbox（url 判重不重复建）；裸域名自动补 https；cover 只收 http(s) 绝对地址 |
| update | id + 补丁字段（title/description/tags 整表替换/starred/status/note/url/cover） | 只更新提供的字段；status 空串清除；url 改不重算 id |
| move | id, dest_dir | 归位（相对根；目录不存在会创建——唯一建目录口子；拒绝绝对路径与 `..`） |
| propose_move | id, dest_dir, reason | 建议归位（不动文件，进待确认清单 pending-moves.jsonl，App 内人拍板） |
| about | — | 整理手册 markdown（list_inbox → get → move/propose_move 流程约定） |
| delete | id | 移入系统废纸篓（可恢复） |

- **进程模型**：MCP 只在应用运行时可用（读写全由应用处理，与界面共用同一 WikiLibrary）；应用未运行时 `--mcp` 的本地「不可用」实例应答握手并如实回报。

## 扩展回环协议（ShareExtension · `ShareExtension/ShareSubmission.swift`）

- **发现**：每次唤起现读 channel.json（不缓存）：主端点 `~/Library/Application Support/Curator/channel.json`（非沙盒主应用与 `--mcp` 读），尽力镜像 App Group `group.dev.curator.channels` 容器（沙盒分享扩展读；自签环境下主应用写组容器会被拒，故镜像尽力而为）。内容 `{port, token, pid}`，0600，start 原子写、stop/退出即删。pid 仅辅助探测；通道死活的唯一判据是提交结果本身。
- **提交**：单次 POST（零队列/零缓存/零重试，5s 请求超时）；multipart boundary `curator-share-extension`，部件 = payload JSON + 可选 image；鉴权仅 `X-Curator: 1`（零配对，不需要读 token）。
- **载荷转换**（URL > 图片 > 文本 取第一个可转换项）：URL 项 → `source:url`；文本可解析 http(s) → url，否则 `name`；图片 → `imageData`。类型预览用共源 `CaptureTypeInference`（仅展示，不预设 suggestedType）。
- **失败四态**（`ShareFailureReason`）：appNotRunning（目录缺失/连接拒绝/stale）/ channelUnreachable（已连接超 5s）/ serverRejected(status) / invalidItem；四态全给「打开 Curator」出口，绝不自动重发。

## 数据契约（frontmatter · `FrontmatterCodec`）

文件 = `---\n` + YAML 子集 + `---\n` + 正文。支持顶层标量/流式列表/块式列表（宽容）/`|``|-` 字面块/双单引号；未知键整段原样保留（agent 加键不丢）。已知键序（编码钉死）：`id, title, url, site, type, tags, starred, status, created, source, description, image, cover, author, duration, combo, note`。`type` 五值闭集（product/techStack/designImage/article/videoLink）；`source` 四值（manual/extension/share/migration）；`status` 四段（wants/tried/using/abandoned）；`id` = SHA256(canonicalKey) 前 4 字节 hex；canonicalKey = `URLNormalizer.key(url)`（剥协议/www/尾斜杠/.git、小写）或 `manual/<type>/<标题小写>`。必填：id/title/type/created。

## 内部 Swift 协议面（端口与注入缝）

- `WikiCaptureSubmitting.submit(CapturePayload) async throws -> WikiCaptureOutcome`（created(item, degradedMetadata)/existing(item)）——通道/面板/MCP 共用收录端口
- `MetadataFetching.fetch(URL) -> FetchedMetadata`——唯一出网端口（GET-only、两 GET 上限口径、字节封顶、重定向 ≤5 跳）
- `ArticleExtracting.extract(URL) -> ArticleExtraction?`——离屏提取端口
- `ImageStoring` / `ImageReading`——图片写/读面（不透明 `<uuid>.<ext>` ref）
- `ItemStoring & UserMarking`（`LibraryCorePort`，旧代 SwiftData 契约 C1）
- `CaptureLogging` / `ItemStoreLogging`——Pulse 留痕旁路
- `PreviewPageFetching`——网格预览图 head 读取（后台 actor）
- `LinkOpener`——NSWorkspace/剪贴板系统接缝（测试可注入）

## JS 注入面与启动参数

- `window.__curatorExtractArticle()`：extractor-bundle.js 同步入口，返回 `{title, body, faviconUrl}` JSON 串或 null（body null = Readability 拒绝/64 字下限/守卫超时）；App 侧 favicon 弃用该字段。
- WKScriptMessageHandler `curatorBodyHeight`：正文 WebView 量高回报（根节点 id `curator-body`）。
- 启动参数：`--mcp`（stdio 转发进程）；`--curator-dump-stats` / `--curator-autoquit` / `--curator-open-capture`（冒烟自检）；`--curator-export-wiki [--curator-wiki-root=]`（SwiftData→文件树一次性导出）。

> 对 Android 只读预览端：以上**没有**可直接复用的远端读面——/health 与 /capture 是收录面，读能力全在 /mcp JSON-RPC（需主 token 且 Host 校验只认回环）。详见 developer-scan.md Handoff Summary。
