# Architecture — Curator

## Architecture Analysis

### System Overview
单仓多端系统，四个构建产物：主应用 `Curator`（SwiftUI，非沙盒）、分享扩展 `ShareExtension`（appex，沙盒，回环 client 是唯一授权网络面）、单元/UI 测试 target、npm 子包 `extractor`（TypeScript 提取引擎，rolldown 打成 IIFE 提交为 `Curator/Resources/extractor-bundle.js`）；v0.2.0 起新增第五产物 `android/`（Kotlin/Compose 只读客户端 `Curator Reader`，独立 Gradle 工程，不进 build.sh 流水线）。运行期数据面是磁盘上的 Markdown 文件树（默认 `~/Curator`）；Mac 侧一切写路径收口在应用进程内的 `FileStore`（原子写），UI、MCP、HTTP 通道共用同一个 `WikiLibrary` 内存投影——同进程单写者，无文件监听、无轮询（外部改动靠启动/切根/手动 refresh 的 stat 指纹跳扫）。网络面双服务并立：回环收录/转发通道（127.0.0.1:43180，写面）与 tailnet 只读面（100.x:43181，GET-only），端口、路由、token 互不共享。

### Architectural Style
**单进程桌面单体 + 本机回环服务面 + 私网只读面**（monolith with loopback write façade and tailnet read façade）。证据：MCP 与分享扩展都是经 `127.0.0.1` 回环 HTTP 进入同一应用进程（`CaptureServer`）；`Curator --mcp` 只是 stdio→HTTP 转发进程，绝不自己读写文件（`WikiMCPServer.runAndExit` + `WikiMCPForwarder`）；Android 端经 Tailscale 直连 `RemoteReadServer`（只监听 100.64.0.0/10 tailnet 接口），Mac 端零新增出网点（远程封面 URL 由端侧直载）。无服务端、无数据库（文件树即库），无外部消息队列。

### Component Relationships
```mermaid
flowchart LR
    subgraph capture_inputs[收录入口]
        HK[GlobalHotkeyCenter ⌘⇧C]
        QCP[QuickCapturePanel 玻璃面板]
        DROP[拖拽 WikiDropSupport]
        SE[ShareExtension 独立进程]
        MCPSTDIO["Curator --mcp 转发进程"]
        AGENT[AI agent · MCP 客户端]
    end
    subgraph app[Curator 主进程 · MainActor]
        CS[CaptureServer 回环 127.0.0.1:43180 写面]
        RRS[RemoteReadServer tailnet :43181 只读面]
        MCS[WikiMCPServer JSON-RPC]
        TOOLS[WikiMCPTools 10 工具]
        WCS[WikiCaptureService 收录编排]
        MF[MetadataFetcher 唯一出网点]
        WAE[WebArticleExtractor 离屏 WKWebView]
        WL[WikiLibrary 内存投影]
        FS[FileStore 原子写]
        UI[WikiSceneUI 三栏/网格 + SettingsUI 含远程只读面板]
    end
    subgraph android_dev[Android 设备]
        READER[Curator Reader · Compose]
    end
    subgraph disk[磁盘事实源]
        TREE[(~/Curator 文件树 .md + images/)]
        CH[(channel.json · App Support)]
        RRT[(remote-read-token.json 0600)]
        PROP[(pending-moves.jsonl)]
        CACHE[(Caches: logos · preview-urls)]
    end
    HK --> QCP
    QCP --> WCS
    DROP --> WCS
    SE -->|POST /capture multipart| CS
    AGENT <-->|stdio| MCPSTDIO
    MCPSTDIO -->|POST /mcp + 主 token| CS
    CS --> WCS
    CS --> MCS
    MCS --> TOOLS
    TOOLS --> WCS
    TOOLS --> WL
    READER -->|GET /api/v1/* + X-Curator-Token| RRS
    RRS --> WL
    UI --> WL
    WL --> FS
    FS --> TREE
    CS --> CH
    RRS --> RRT
    TOOLS --> PROP
    UI --> CACHE
    WAE -.注入.- EXTB[extractor-bundle.js IIFE]
```
<!-- Text fallback: 收录入口（热键→玻璃面板、拖拽、分享扩展进程、MCP agent 经 --mcp 转发进程）全部汇入主进程：分享扩展与转发进程打回环 HTTP 到 CaptureServer（127.0.0.1:43180，读 channel.json 发现端口），/capture 转 WikiCaptureService，/mcp 转 WikiMCPServer→WikiMCPTools；面板/拖拽直调 WikiCaptureService。WikiCaptureService 调 MetadataFetcher（唯一出网点）与 WebArticleExtractor（离屏 WKWebView 注入 extractor-bundle.js），写经 WikiLibrary→FileStore 原子落 Markdown 文件树。远程只读面（v0.2.0）：Android 端 Curator Reader 扫设置页二维码拿 {host,port,token}，GET /api/v1/*（X-Curator-Token 头）直连 RemoteReadServer（只绑 tailnet 接口），RemoteReadServer 读同一份 WikiLibrary 内存投影返回 JSON/图片字节——零写路径。CaptureServer 写 channel.json，RemoteReadServer 写 remote-read-token.json（0600），MCP propose_move 写 pending-moves.jsonl，UI 读 Caches 下的 logos/preview-urls。 -->

### Data Flow
- **写路径（唯一，Mac 进程内）**：入口 → `CapturePayload` → `WikiCaptureService.submit`（类型识别 → canonicalKey 判重 → 元数据抓取/合并 → 正文提取登记）→ `WikiLibrary.create` → `FileStore`（frontmatter 编码 + 同卷原子写）→ 就地更新内存 `items`（version+1 触发 @Observable）。
- **读路径（Mac 本机）**：`FileStore.scan` 全量解析 `.md` → `WikiItem[]`（created 倒序）→ `WikiQuery`（scope 过滤 + 加权搜索 memo）/`WikiTree`（目录树 memo）供 UI；MCP 的 search/tree/get 走同一份内存。
- **读路径（Android 远程，v0.2.0）**：`RemoteReadServer` 五端点全读自同一 `WikiLibrary` 内存投影（FR1.5 同源一致性）——tree 映射 `WikiTree`、search 复用 `WikiQuery` 权重语义、目录过滤复用 `WikiQuery.directoryMatches`、图片字节经 `WikiLibrary.imageData`（FileStore 安全化解析）；分页 50/页、上限 200，不受 MCP 截断口径约束。
- **跨进程发现**：`CaptureServer.start` 写 `channel.json`（{port, token, pid}，0600）到 `~/Library/Application Support/Curator/`（主端点，MCP 转发端读）并尽力镜像到 App Group 容器（分享扩展读）；stop/退出即删。远程只读面无发现文件——配置经 QR 载荷 {v:1, host, port, token} 点对点下发（Android 端 DataStore 持久化），token 落 `remote-read-token.json`（0600）。
- **旁路缓存**：favicon 落 `Caches/Curator/logos`；网格预览图地址解析记 `Caches/Curator/preview-urls`（7 天 miss TTL、并发 4）；错误留痕进 Pulse 本地日志库。

### Key Design Decisions
1. **文件树即数据库**：frontmatter YAML 子集编解码（未知键原样保留——agent 可加自有键不丢）；id 从 canonicalKey 恒定推导（SHA256 前 4 字节），move 不断链。
2. **同进程单写者**：MCP 与界面共用 `WikiLibrary`，无文件监听/轮询；外部改动仅启动/切根/手动 refresh 拉（stat 指纹优化）。远程只读面继承同源原则——五个端点全读同一内存投影，零写路径（FR1.5）。
3. **回环即写边界，tailnet 即读边界**：写面（43180）`requiredLocalEndpoint=127.0.0.1` + Host 头白名单 + 通道头（`X-Curator: 1`，防网页免预检投毒）+ 主 token（仅 /mcp）；读面（43181）只绑 tailnet 接口（`TailnetInterface.isTailnetIPv4` 100.64.0.0/10 判定）+ 256bit token 恒定时间比较 + 401 同构防探测。零配对改造（2026-11-20）后写面 /health 与 /capture 无需凭据。
4. **手写 HTTP/1.1 帧**：两个服务（CaptureServer/RemoteReadEngine）同构约定——Content-Length-only 小帧面、「先回再断」定序、头 16KB 上限、队列封闭 `@unchecked Sendable` + semaphore/PortBox happens-before 注释成文。
5. **一个提取引擎两处消费**：extractor TS 包是唯一规格源，App 离屏 WKWebView 注入同一 bundle（浏览器扩展壳 2026-11-22 退役并已提交删除）。
6. **收录即收不等待**：正文提取是落库后的异步回填（enrichBody），失败静默降级为链接条目。
7. **Swift 6.0 默认 MainActor + 纯层 nonisolated**：enum 命名空间 + static 纯函数（CaptureTypeInference/BilibiliVideoLink/HeadMetadataParser/WikiQuery/RemoteReadRouter/RemoteReadModels 等）可被任意隔离域与扩展进程共源编译。
8. **Android 端零业务逻辑**：Reader 只做「读取 + 错误折叠」（LibraryRepository 把 HTTP/IO 异常折叠成 LibraryError 四类），搜索权重、排序、分页口径全在 Mac 端执行——端侧不猜语义。

### Improvement Opportunities
- **Android share target 无直连面**（当前 intent 课题）：写面 /capture 只绑回环 + Host 白名单只认 127.0.0.1——手机直连需新绑定面或放宽准入，`X-Curator` 通道头语义必须保留；RemoteRead 已示范 tailnet 绑定 + token 准入 + QR 配对的完整积木。
- SwiftData 旧代核心整套并存于主 target（迁移/导出专用），长期可拆出或条件编译。
- MCP 工具结果无分页/流式（list_inbox 截 200 条、search 上限 100），移动端大批量读已由 /api/v1/ 分页绕开，MCP 侧未改。
- `extractor-bundle.js` 为手动同步的提交产物，忘跑 `scripts/build-extractor.sh` 会造成引擎漂移。
- android/ 构建/单测（gradle 门）未集成进 build.sh 流水线，发布时 Android 面不随流水线验证。

## Interaction Diagrams

### 业务事务 1：分享菜单收录一条 URL（跨进程）
```mermaid
sequenceDiagram
    participant U as 用户（分享菜单）
    participant SE as ShareExtension 进程
    participant CH as channel.json（App Group 镜像）
    participant CS as CaptureServer（回环）
    participant WCS as WikiCaptureService
    participant FS as FileStore / 文件树
    U->>SE: 选中分享项
    SE->>CH: 现读（不缓存）
    alt 目录缺失
        SE-->>U: 失败态 appNotRunning +「打开 Curator」
    else
        SE->>CS: POST /capture（multipart, X-Curator: 1）
        CS->>CS: Host 校验 + 通道头校验 + Content-Length 闸门
        CS->>CS: 流式喂 MultipartParser（10MB 图限内）
        CS->>WCS: finish() 定形 + 5s 预算转接（MainActor）
        WCS->>WCS: 类型识别 → canonicalKey 判重
        WCS->>WCS: 元数据抓取合并（失败降级裸链接）
        WCS->>FS: library.create（frontmatter 原子写 _inbox/）
        FS-->>WCS: WikiItem
        WCS-->>CS: {outcome, item} 200
        CS-->>SE: 200 JSON
        SE-->>U: ✓ 自动关
    end
```
<!-- Text fallback: 用户在分享菜单选分享项 → ShareExtension 每次现读 channel.json（App Group 镜像）；缺失即失败态 appNotRunning 并给「打开 Curator」出口。命中则单次 POST /capture（multipart，X-Curator: 1 头，5s 超时）。CaptureServer 先做 Host 白名单 + 通道头 + 长度闸门校验，流式喂 MultipartParser 收体，完成后移交 MainActor 编排：WikiCaptureService 做类型识别与 canonicalKey 判重，抓元数据合并（失败降级裸链接、404/410 拒收），经 WikiLibrary.create 由 FileStore 原子写 _inbox/ 下的 .md；outcome（created/existing + 最小 item 字段）以 200 JSON 回给扩展，扩展 ✓ 自动关。任何超预算/异常由 5s 竞速兜底回 500 并留痕。 -->

### 业务事务 2：agent 经 MCP 归位一条待整理条目
```mermaid
sequenceDiagram
    participant A as AI agent（MCP 客户端）
    participant F as Curator --mcp（stdio 转发进程）
    participant CH as channel.json（App Support）
    participant CS as CaptureServer /mcp
    participant S as WikiMCPServer
    participant T as WikiMCPTools
    participant WL as WikiLibrary
    participant FS as FileStore / 文件树
    A->>F: JSON-RPC 一行（stdio）
    F->>CH: 现读 {port, token, pid}
    F->>F: pid 存活探测（kill 0）
    alt 应用未运行
        F-->>A: 本地「不可用」实例应答（工具调用如实报不可用）
    else
        F->>CS: POST /mcp（原样 JSON + X-Curator-Token）
        CS->>S: handleLine（MainActor）
        S->>T: tools/call(name, args)
        T->>WL: list_inbox / get(id) 读内存
        T->>WL: move(id, dest_dir) 或 propose_move
        WL->>FS: move=建目录+移动文件；propose=写 pending-moves.jsonl
        T-->>S: markdown 文本结果
        S-->>CS: JSON-RPC result（200；通知类 204）
        CS-->>F: 响应体
        F-->>A: stdio 写回一行
    end
```
<!-- Text fallback: agent 的每条 JSON-RPC 经 stdio 进入 Curator --mcp 转发进程；转发进程现读 App Support 下的 channel.json（主 token + pid），pid 存活才把请求原样 POST 到 127.0.0.1:43180/mcp（带 X-Curator-Token，恒定时间比较）。应用内 WikiMCPServer 判定协议代际（_meta.protocolVersion 有无），WikiMCPTools 执行工具：list_inbox/get 读 WikiLibrary 内存，move 经 FileStore 建目录并移动文件（id 不变），拿不准的 propose_move 只写 pending-moves.jsonl 待 App 内人拍板。结果以 markdown 文本回 JSON-RPC result，经转发进程 stdio 写回 agent；应用未运行时由本地「不可用」实例应答，绝不自行读写文件。UI 与 MCP 共用同一 WikiLibrary 实例，写完界面即刻可见。 -->

### 业务事务 3：热键收录当前浏览器页（进程内）
```mermaid
flowchart TD
    A[⌘⇧C 全局热键 Carbon] --> B[FrontmostSource.read 前台浏览器快照]
    B -->|AX 主路：AXManualAccessibility + WebArea 爬树| C[URL + 标题]
    B -->|AppleScript 兜底：Safari front document / Chromium active tab| C
    B -->|非浏览器| D[回落剪贴板预填]
    C --> E[QuickCaptureCenter.requestBegin seed+title]
    D --> E
    E --> F[QuickCapturePanel 非激活玻璃面板上屏]
    F --> G[↩ 提交 · WikiCaptureService.submit]
    G --> H[落库 _inbox/ → 面板即收]
    G --> I[正文提取登记 → 落库后 Task 异步 enrichBody]
    H --> J[ToastCenter 独立玻璃浮窗报结果]
```
<!-- Text fallback: 全局热键 ⌘⇧C（Carbon RegisterEventHotKey）同步触发；先读前台浏览器（AX API 主路，Chromium 需先设 AXManualAccessibility；AppleScript 兜底仅 Safari/Chromium 家系），拿到当前页 URL+标题即预填快捷收录面板（非激活 NSPanel，不抢焦点），否则回落剪贴板预填。↩ 提交走 WikiCaptureService.submit：识别、判重、元数据抓取后落 _inbox/，面板即收、结果由独立 toast 浮窗告知；正文提取只登记 URL，落库后由后台 Task 经离屏 WKWebView 注入 extractor-bundle.js 异步回填（body 为空才补，失败静默）。 -->

### 业务事务 4：Android 扫码配对并远程浏览（v0.2.0，跨设备）
```mermaid
sequenceDiagram
    participant U as 用户（Android）
    participant R as Curator Reader
    participant SP as 设置页 RemoteReadSettingsPane
    participant RS as RemoteReadServer（tailnet :43181）
    participant E as RemoteReadEngine（NWListener）
    participant WL as WikiLibrary（同一内存投影）
    U->>SP: 开「允许远程只读访问」
    SP->>RS: start()
    RS->>RS: hostProvider 取首个 tailnet IPv4（无 → degraded 提示）
    RS->>E: bind(host, 43181) + activate(token)
    RS->>RS: loadOrCreate() token 落 remote-read-token.json（0600）
    SP->>U: 出示二维码 {v:1, host, port, token}
    U->>R: 扫码（zxing）或手动粘贴
    R->>R: ConnectionPayload.parse（v≠1/缺字段 → null）
    R->>RS: GET /api/v1/tree（X-Curator-Token 试连）
    E->>E: token 恒定时间比较（先于路由）
    E->>RS: 路由命中移交 MainActor
    RS->>WL: library.tree 读内存
    WL-->>RS: TreeNode[]
    RS-->>R: 200 JSON
    R->>R: 试连通过才存 DataStore → 进库浏览
    loop 浏览（列表翻页/详情/搜索/图片）
        R->>RS: GET /api/v1/items | items/{id} | search | images/{id}
        RS->>WL: items/item(id)/WikiQuery 搜索/imageData
        WL-->>RS: WikiItem 投影 → RemoteReadModels DTO
        RS-->>R: 200 JSON / 图片字节（404 同构）
    end
```
<!-- Text fallback: 用户在 Mac 设置页打开远程只读开关：RemoteReadServer.start 幂等清场后经 hostProvider 取首个 tailnet IPv4（100.64.0.0/10，未装 Tailscale 即 degraded 呈现原因不阻断），RemoteReadEngine 以 requiredLocalEndpoint 只绑该地址，token 经 loadOrCreate 生成（256bit 熵，0600 落盘）。设置页出示二维码（CoreImage CIQRCodeGenerator，载荷 {v:1,host,port,token}）。Android 端扫码或手动粘贴同一载荷，ConnectionPayload.parse 容错解析（版本不认识即拒绝），先 GET /api/v1/tree 试连，通过才写 DataStore 进入库浏览。此后每个请求带 X-Curator-Token：RemoteReadEngine 恒定时间比较（先于路由，401 字节级同构防探测），命中后移交 MainActor 编排层——五个端点全部读同一份 WikiLibrary 内存投影（tree 走 WikiTree、items 走 items 过滤、search 走 WikiQuery 权重、images 走 imageData 经 FileStore 安全化解析），分页 50/页上限 200；「再生成」token 即吊销：旧 token 下一次请求 401，端侧提示重新扫码。全程零写路径——Reader 端无缓存无离线副本，Mac 不可达即显式错误态。 -->
