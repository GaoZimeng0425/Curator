# Architecture — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）

## Architecture Analysis

### System Overview

Curator 是**单进程 macOS 应用 + 两个卫星进程**的本地优先（local-first）系统：

- **主应用进程**（`Curator.app`）：持有全部状态——`WikiLibrary`（内存投影 + 版本计数）、`CaptureServer`（回环 HTTP 通道，随应用启动、退出即失效）、`WikiMCPServer`（挂在 `/mcp` 端点上，与界面共用同一 library 实例）。
- **MCP 转发进程**（`Curator --mcp`，由 agent 的 MCP 客户端按 stdio 拉起）：**零业务**。读 channel.json 找到运行中的应用，逐行 JSON-RPC 原样 `POST /mcp`；应用未运行时由本地「不可用」实例应答握手（如实报「Curator 未运行」，绝不自己读写文件）。
- **ShareExtension 进程**（沙盒 appex）：现读 App Group 容器里的 channel.json，单次 `POST /capture`（5s 超时，不重试）。
- **浏览器扩展**（独立 MV3，非本仓库构建产物运行时）：配对码 `host:port:token`，`POST /capture`（2s 客户端窗口）+ `GET /health` 探测。

数据事实来源是**磁盘上的 markdown 文件树**（默认 `~/Curator/`，布局 `{_inbox, images, <主题>/...}`）；一切写路径收口在 `FileStore`（同卷 tmp+rename 原子写；删除 = 废纸篓）。

### Architectural Style

**单体应用 + 本地回环服务面（monolith with local loopback API）**，证据：

- 唯一可执行 + 内嵌 appex（project.yml `Curator → ShareExtension` target 依赖）。
- 进程间通信全部走 `127.0.0.1` HTTP（`NWListener` 强制 `requiredLocalEndpoint` 回环）+ 两个共享文件（channel.json / pair.json，均 0600 原子写）。
- 无云端、无后台守护、无远端 CI——发布是本地脚本（build.sh：门禁 → archive → 手签 → DMG → /Applications）。

并发模型：Swift 6 严格并发，`SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor` + Approachable Concurrency；纯函数/纯 IO 层显式 `nonisolated`（FileStore、FrontmatterCodec、WikiQuery、MultipartParser 等）；网络引擎状态封闭在自有串行队列（`@unchecked Sendable` 的唯一理由）。

### Component Relationships

```mermaid
flowchart TB
    subgraph entries["收录入口（四条，同一条编排）"]
        HOTKEY["⌘⇧C 全局热键<br/>GlobalHotkeyCenter"]
        PANEL["QuickCapturePanel<br/>玻璃面板"]
        DROP["拖拽 WikiDropSupport"]
        SHARE["ShareExtension 进程<br/>(沙盒 appex)"]
        EXT["浏览器扩展 MV3<br/>extension/"]
        AGENT["MCP 客户端<br/>(ZCode 等)"]
    end

    subgraph loopback["回环通道 127.0.0.1:随机端口"]
        CS["CaptureServer<br/>(编排层, MainActor)"]
        ENG["CaptureServerEngine + Connection<br/>(NWListener, 串行队列状态机)"]
        MP["MultipartParser<br/>(流式, 10MB/1MB 上限)"]
    end

    subgraph mcp["MCP 面"]
        FWD["WikiMCPForwarder<br/>Curator --mcp"]
        SRV["WikiMCPServer<br/>(JSON-RPC 双代际)"]
        TOOLS["WikiMCPTools<br/>10 个工具"]
    end

    subgraph core["领域核心（MainActor）"]
        CAP["WikiCaptureService<br/>收录编排"]
        LIB["WikiLibrary<br/>@Observable 运行时"]
        FS["FileStore<br/>原子写/废纸篓"]
        PPS["PendingProposalStore<br/>pending-moves.jsonl"]
    end

    subgraph outbound["出网点（各一个）"]
        MF["MetadataFetcher<br/>GET-only/字节封顶"]
        PIR["PreviewImageResolver<br/>(actor, og:image)"]
    end

    subgraph ui["SwiftUI 界面"]
        SCENE["WikiSceneView<br/>列表/网格双模式"]
    end

    subgraph disk["磁盘"]
        TREE[("~/Curator 文件树<br/>md + images/" )]
        CHDIR[("channel.json / pair.json<br/>App Support + App Group 镜像")]
        CACHE[("Caches: logos/<br/>preview-urls/")]
    end

    HOTKEY --> PANEL --> CAP
    SCENE --> PANEL
    DROP --> CAP
    SHARE -->|POST /capture + 主token| ENG
    EXT -->|POST /capture + 配对码| ENG
    AGENT -->|stdio| FWD -->|POST /mcp + 主token| ENG
    ENG --> MP --> CS --> CAP
    ENG -->|/mcp| SRV --> TOOLS
    TOOLS --> CAP
    TOOLS --> LIB
    CAP --> MF
    CAP --> LIB --> FS --> TREE
    LIB --> PPS
    SRV --- CHDIR
    CS --- CHDIR
    SCENE --> LIB
    SCENE --> PIR --> CACHE
    MF --> CACHE
```

文本回退：四类入口（热键面板/拖拽/分享扩展/浏览器扩展/MCP 客户端）汇入回环通道或直接调用 WikiCaptureService；WikiLibrary 经 FileStore 读写 `~/Curator` 文件树；channel.json/pair.json 是扩展与转发进程找应用的唯一凭据；MetadataFetcher 与 PreviewImageResolver 是仅有的两个出网模块。

### Data Flow

**写入（唯一同径）**：任意入口 → `WikiCaptureService.submit(CapturePayload)` → `CaptureTypeInference`（类型）→ `WikiID.derive(canonicalKey)`（判重，命中即返回 existing）→ `MetadataFetcher.fetch`（url 时：og 元数据 + favicon + GitHub README，失败降级/404 拒收）→ `WikiLibrary.create` → `FileStore.create`（`_inbox/<slug>-<id>.md` 原子写）→ 内存就地插入 + version+1 → SwiftUI 经 @Observable 即刻刷新。

**读取**：启动首帧后 `WikiLibrary.refresh()` 全量扫描一次（DirectoryFingerprint stat 指纹去重解析）；此后内存即事实（用户裁决：不轮询不监听）。`filtered`/`tree`/`topTags` 按 version 记忆化。

**agent 归位**：MCP `move` → `WikiLibrary.move` → `FileStore.move`（含建目录）；`propose_move` → `PendingProposalStore.add`（JSONL 原子替换）→ 侧栏「待确认」→ 人采纳 = 真 move。

### Key Design Decisions

1. **文件树即数据库**（替代 SwiftData 旧架构）：md+frontmatter 为事实，FrontmatterCodec 只支持 YAML 子集但**未知键原样保留回写**（agent 加的键不丢）；id 从 canonicalKey 恒定推导（SHA256 前 4 字节），move 不断链。
2. **MCP 与界面同一写入路径**：`WikiMCPServer` 挂在应用进程内、共用 `WikiLibrary` 实例；`Curator --mcp` 只转发——「agent 归位即刻对 UI 可见，无需任何文件监听」。
3. **安全边界=模块边界**：`MetadataFetcher`/`PreviewPageFetcher` 是唯二出网点（GET-only、两层超时、字节封顶、重定向封顶、无 DOM 解析）；CaptureServer 引擎层恒定时间 token 比对 + 401 同构响应；`/mcp` 只认主 token（配对码权限止于收录）；扩展 host_permissions 仅回环。
4. **降级不阻断**：通道 degraded（目录写不进/端口耗尽）不拦主应用（NFR5.2）；favicon/README/预览图失败均独立降级留痕（Pulse 本地日志）。
5. **性能三招**：DirectoryFingerprint（无变化整跳 761 文件解析）、WKWebView 复用池（maxIdle=2 + 预热，省 30-90ms web 进程启动）、系统 List/LazyVGrid + `.equatable()` 卡片（点选只重算新旧两张）。
6. **Xcode 27 签名绕行**：`CODE_SIGNING_ALLOWED=NO` 编译（App Group entitlement 索要 profile 会挡构建），build.sh ③ 用自签身份 octok-dev 手签 .appex 与主 app。

### Improvement Opportunities

- 旧 SwiftData 层（Stores/Models/LibraryItem/Parsing/Migration ~3.2k 行）与死代码 AppModel.swift 在仓无消费（除一次性导出），可整体退役收缩源码面（见 code-quality-assessment.md）。
- WikiSceneView 头注释仍述「2s 轮询」——文档与 2026-11-14「不轮询」裁决矛盾，应更正以免误导后续开发。
- `URLNormalizer.key` 与 `URLFixup.httpsURL` 语义相邻但分居两处；`sanitizeProposedDir`（MCP）与 `WikiSlug.sanitizedDirectory`（FileStore）是两份同语义实现（已知注释在案）。
- 回环 HTTP 为手写帧（Content-Length-only、无 chunked/keep-alive），扩展面若要长连接/流式需评估。

## Interaction Diagrams

### 收录链路（三入口 → 通道/编排 → 落盘）

```mermaid
sequenceDiagram
    participant U as 用户/Agent
    participant EX as 浏览器扩展/分享扩展
    participant ENG as CaptureServerEngine(回环)
    participant CS as CaptureServer(编排)
    participant CAP as WikiCaptureService
    participant MF as MetadataFetcher(出网)
    participant LIB as WikiLibrary
    participant FS as FileStore

    alt 入口 A：应用内（热键⌘⇧C / 拖拽）
        U->>CAP: QuickCapturePanel / WikiDropSupport<br/>submit(CapturePayload)
    else 入口 B：浏览器扩展 / 分享菜单
        EX->>ENG: POST /capture (multipart, X-Curator-Token)
        ENG->>ENG: 恒定时间 token 比对(主token/配对码)
        ENG->>MP: 流式喂体 MultipartParser(10MB/1MB 上限)
        MP->>CS: finish() → CaptureMultipart
        CS->>CS: 5s 硬预算竞速
        CS->>CAP: submit(payload + body/title/favicon)
    else 入口 C：MCP create
        U->>SRV: tools/call create (经 --mcp 转发 POST /mcp)
        SRV->>CAP: submit(payload, source=.manual)
    end
    CAP->>CAP: CaptureTypeInference.infer<br/>(视频域名表含 bilibili/b23.tv)
    CAP->>CAP: WikiID.derive(canonicalKey) 判重
    alt 已在库
        CAP-->>U: .existing(item)
    else 新条目(source=.url)
        CAP->>MF: fetch(url) GET-only·8s/15s·字节封顶
        alt GitHub 仓库
            MF->>MF: API 三连(repo元数据+README+favicon)
        else 通用页面
            MF->>MF: head 区声明级提取 og:*
        end
        MF-->>CAP: title/site/description/favicon(失败降级,404/410拒收)
        CAP->>LIB: create(item)
        LIB->>FS: 原子写 _inbox/<slug>-<id>.md
        LIB-->>U: .created(item, degraded) · @Observable 即刻刷新 UI
    end
```

文本回退：三个入口（应用内面板/拖拽、扩展 HTTP、MCP create）最终都到 `WikiCaptureService.submit`；HTTP 通道多两层（token 鉴权、multipart 流式解析、5s 预算）；MCP 路径上 `/mcp` 端点只认主 token，且由 `Curator --mcp` 转发进程把 stdio 行转成 POST。

### 网格渲染链路（卡片图源解析 + Kingfisher）

```mermaid
flowchart TD
    CARD["WikiGridCard(item)"] --> PS["PreviewSource.forItem<br/>优先级: 本地image > cover > 页面page"]
    CARD --> LPI["LinkPreviewImage"]
    LPI --> MEMO{"PreviewURLMemo<br/>(内存, 页面→图址)"}
    MEMO -->|命中| KF["KFImage(Kingfisher)<br/>下载·Downsampling缩图·内存+磁盘缓存"]
    MEMO -->|未命中且源=page| RES["PreviewImageResolver (actor)<br/>并发≤4 · 同页合并 in-flight"]
    RES --> DISK{"磁盘记录<br/>Caches/Curator/preview-urls/&lt;sha256&gt;"}
    DISK -->|有图址/7天内负缓存| KF
    DISK -->|unknown| FETCH["PreviewPageFetcher<br/>GET-only·8s/15s·4MB封顶·离主线程"]
    FETCH --> HEAD["HeadMetadataParser.previewImageURL<br/>og:image:secure_url → og:image → twitter:image"]
    HEAD --> WRITE["写回磁盘记录(空文件=负缓存7天)"]
    WRITE --> KF
    KF -->|成功| IMG["卡片预览图(淡入)"]
    KF -->|失败| LOGO["SiteLogoView 兜底<br/>LogoStore favicon 缓存 → 字母芯片"]
    LOGO --> CACHE2["~/Library/Caches/Curator/logos/<br/>魔数嗅探·同域仅尝试一次"]
```

文本回退：卡片先按 `image`（本地）→ `cover`（frontmatter，agent 可写）→ `page`（og:image 现解析）选源；页面类图源经 PreviewImageResolver（actor，磁盘正/负缓存 + 并发闸门）拿到图片地址后交 Kingfisher 下载缓存；任一环节失败回落站点图标，再失败落字母芯片——联网不是硬依赖。

### MCP 转发时序（agent ↔ 应用）

```mermaid
sequenceDiagram
    participant A as MCP 客户端(ZCode)
    participant F as Curator --mcp(转发进程)
    participant E as CaptureServerEngine
    participant S as WikiMCPServer(应用内)
    participant L as WikiLibrary

    A->>F: initialize (stdio, 每行一条 JSON-RPC)
    F->>F: 读 channel.json(端口+token+pid)·pid 存活探测
    F->>E: POST /mcp (X-Curator-Token=主token, 120s 上限)
    E->>S: handleLine (MainActor)
    S-->>F: 200 JSON (双代际协议握手)
    A->>F: tools/call list_inbox / get / move / propose_move
    F->>S: 同上转发
    S->>L: 与界面同径读写(就地更新内存)
    S-->>F: 结果(markdown 文本)
    F-->>A: content text (stdio 回写)
    Note over F,S: 应用未运行 → 转发进程本地「不可用」实例应答:<br/>握手照常、工具调用如实报「Curator 未运行」
```

文本回退：`Curator --mcp` 进程不含业务，逐行转发给运行中应用的 `/mcp`；结果原样回写 stdio；应用不在时握手仍成立但工具调用报不可用。
