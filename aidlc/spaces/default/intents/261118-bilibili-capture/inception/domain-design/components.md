# 组件目录 — bilibili-capture

上游输入:需求 `inception/requirements-analysis/requirements.md`、故事 `inception/user-stories/stories.md`、CodeKB `architecture.md`/`component-inventory.md`、团队实践。

组件共 11:新 3(★),按 CodeKB 现役名分列的既有扩展 8。依赖声明只记**直接调用/直接构造**;图中边集与 yaml depends_on 严格同源。

```yaml
components:
  - name: BilibiliVideoLink
    summary: B 站视频链接的纯函数识别/归一/播放地址构造(零网络零状态)
    behaviour: >
      识别 bilibili.com/www/m.bilibili.com 的 /video/BV…|/video/av… 与 b23.tv 任意路径;
      构造 canonical https://www.bilibili.com/video/<bvid>;构造嵌入播放器地址;
      番剧 ss/ep 与 live.bilibili.com 明确不识别(返回 nil,回落通用路径)。
    responsibilities:
      - URL → VideoRef(bvid/aid)解析
      - VideoRef → canonical URL / playerURL 构造
    depends_on: []
    dependents:
      - component: MetadataFetcher
        interaction: fetch 前识别路由 + 归一
      - component: WikiCaptureService
        interaction: canonical 二次判重与条目 url 取值
      - component: VideoPlaybackArea
        interaction: 由 item.url 现场构造 playerURL(存量兼容)
    external_dependencies: []
    entities:
      - name: BilibiliVideoRef
        identifier: bvid
        attributes: [bvid, aid, canonicalURL, playerURL]

  - name: MetadataFetcher
    summary: (既有,扩展)唯一出网收口;新增 B 站 API 分支与短链解析
    behaviour: >
      既有:GitHubRepoDetection 分支/通用 head 抓取/favicon/GET-only/双超时/字节封顶/重定向≤5跳。
      新增:BilibiliVideoLink 命中时走 B 站分支——b23 经小封顶重定向解析取最终地址,
      调公开视频接口一次取元数据,code=-404 映射既有「链接已死」拒收,其余失败回落通用路径;
      封面 http→https 升级;简介 500 字符同口径截断。
    responsibilities:
      - B 站元数据获取(标题/封面/时长/UP主/简介)+ canonicalURL 回传
    depends_on:
      - component: BilibiliVideoLink
        interaction: 识别与归一
        style: sync
    dependents:
      - component: WikiCaptureService
        interaction: submit 时取元数据
        style: async
    external_dependencies:
      - name: Bilibili web API(x/web-interface/view)
        kind: third-party-api
        purpose: 视频元数据(无鉴权,公开)
    entities:
      - name: BilibiliVideoInfo
        identifier: bvid
        attributes: [title, coverURL, durationSeconds, ownerName, description]

  - name: WikiCaptureService
    summary: (既有,扩展)收录编排;新增 canonical 二次判重与视频字段映射
    behaviour: >
      既有:识别→判重→抓元数据→_inbox 落盘。新增:URL 快速判重未命中且抓取返回
      canonicalURL 时,以 canonical 重派生 id 二次判重,命中返回 .existing;
      未命中则以 canonical 为条目 url;author/duration/cover 只补空缺。
    responsibilities:
      - canonical 判重归一;视频字段落条目
    depends_on:
      - component: BilibiliVideoLink
        interaction: canonical 构造
        style: sync
      - component: MetadataFetcher
        interaction: 元数据获取
        style: async
      - component: WikiItem
        interaction: 构造/补全条目值(字段直接构造)
        style: sync
    dependents: []
    external_dependencies: []
    entities: []

  - name: WikiItem
    summary: (既有,扩展)条目值模型;增 author/duration 与 durationLabel
    behaviour: >
      增 author: String? 与 duration: Int?(通用视频字段,缺省 nil,存量兼容);
      durationLabel 计算属性(mm:ss / h:mm:ss)。本意图不涉及其余既有字段。
    responsibilities:
      - 视频字段存取与时长格式化
    depends_on: []
    dependents:
      - component: WikiCaptureService
        interaction: 字段构造与落盘前补全
      - component: DurationBadge
        interaction: durationLabel
      - component: VideoPlaybackArea
        interaction: cover/url 读取
      - component: WikiGridCard
        interaction: 卡片数据源(既有)
      - component: WikiDetailView
        interaction: author/durationLabel(既有数据源新增两字段)
      - component: FrontmatterCodec
        interaction: 编解码同一值形状(既有)
    external_dependencies: []
    entities:
      - name: WikiItem
        identifier: id
        attributes: [id, title, url, cover, description, author, duration, type, tags, status, note, body]
        # 未列既有字段以 CodeKB component-inventory 为准;description 为本意图 B 站简介落点

  - name: FrontmatterCodec
    summary: (既有,扩展)frontmatter 编解码;author/duration 三处同步
    behaviour: encode 追加键序/knownOrder/decode 映射同步 author/duration;未知键 FrontmatterExtra 保真不变。
    responsibilities:
      - 新字段编解码
    depends_on:
      - component: WikiItem
        interaction: 值形状
        style: sync
    dependents: []
    external_dependencies: []
    entities: []

  - name: DurationBadge
    summary: ★ 网格卡封面右下时长角标
    behaviour: >
      仅当封面加载成功且 duration 非 nil 时显示;黑 60% 胶囊+白字 cardMeta/monospacedDigit;
      装饰性(accessibilityHidden)。
    responsibilities:
      - 时长胶囊呈现与显隐
    depends_on:
      - component: WikiItem
        interaction: durationLabel
        style: sync
      - component: Design
        interaction: durationBadge* token
        style: sync
    dependents:
      - component: WikiGridCard
        interaction: 宿主卡片挂点
    external_dependencies: []
    entities: []

  - name: VideoPlaybackArea
    summary: ★ 详情页 16:9 三态播放区(封面/播放/不可用),内含 WKWebView 封装
    behaviour: >
      封面态:KFImage+中央播放键(44pt),无 WebView;播放态:点击后原位换入
      player.bilibili.com 嵌入(JS 开、nonPersistent、独立实例、autoplay),
      外链拦截交系统浏览器,切条目/Esc 即卸载停播;不可用态:压暗+「在 B 站打开」回退;
      无 cover 条目退化为单行胶囊;仅 b23 存量 url 直接呈现打开原链。
    responsibilities:
      - 站内回看交互与降级
    depends_on:
      - component: BilibiliVideoLink
        interaction: item.url → playerURL(现场解析,不落盘)
        style: sync
      - component: WikiItem
        interaction: cover/url 读取
        style: sync
      - component: Design
        interaction: scrim/play token
        style: sync
    dependents:
      - component: WikiDetailView
        interaction: 宿主详情页挂点
    external_dependencies:
      - name: player.bilibili.com
        kind: third-party-api
        purpose: 官方嵌入播放器
    entities: []

  - name: WikiGridCard
    summary: (既有,扩展)网格卡片;封面区挂 DurationBadge
    behaviour: 封面加载成功状态披露给角标;其余不变。
    responsibilities:
      - 卡片容器与角标挂点
    depends_on:
      - component: DurationBadge
        interaction: 呈现
        style: sync
      - component: WikiItem
        interaction: 卡片数据源(既有)
        style: sync
    dependents: []
    external_dependencies:
      - name: Kingfisher
        kind: other
        purpose: 封面图下载缓存(既有)
    entities: []

  - name: WikiDetailView
    summary: (既有,扩展)详情页;meta 行追加段+播放区挂点
    behaviour: meta 行按需追加 author/durationLabel;描述与正文间挂 VideoPlaybackArea。
    responsibilities:
      - 详情容器与播放区/meta 挂点
    depends_on:
      - component: VideoPlaybackArea
        interaction: 呈现
        style: sync
      - component: WikiItem
        interaction: 字段读取(既有)
        style: sync
    dependents: []
    external_dependencies: []
    entities: []

  - name: Design
    summary: (既有,扩展)Design.swift 样式事实来源;新增视频 token
    behaviour: >
      新增 durationBadge*(scrim/radius/padding/inset)与 play*(buttonSize/hoverScale/animation)
      token;命名 durationBadge* 前缀防与既有 TypeBadge 混淆;视图零魔法数。
    responsibilities:
      - 样式单一事实来源
    depends_on: []
    dependents:
      - component: DurationBadge
        interaction: token
      - component: VideoPlaybackArea
        interaction: token
    external_dependencies: []
    entities: []

  - name: AgentManual
    summary: (既有,内容更新)MCP 代理手册;补 B 站收录说明
    behaviour: 增补:B 站链接(含 b23.tv)自动规范化与补全;新字段 author/duration 可读可用。
    responsibilities:
      - 代理侧文档口径
    depends_on: []
    dependents: []
    external_dependencies: []
    entities: []
```

## Component Diagram

(边集 = yaml depends_on 逐条)

```mermaid
graph LR
  MF[MetadataFetcher] --> BVL[BilibiliVideoLink]
  WCS[WikiCaptureService] --> BVL
  WCS --> MF
  WCS --> WIM[WikiItem]
  FC[FrontmatterCodec] --> WIM
  DB[DurationBadge] --> WIM
  DB --> DS[Design]
  VPA[VideoPlaybackArea] --> BVL
  VPA --> WIM
  VPA --> DS
  WGC[WikiGridCard] --> DB
  WGC --> WIM
  WDV[WikiDetailView] --> VPA
  WDV --> WIM
```

<!-- Text fallback: BilibiliVideoLink 被 MetadataFetcher/WikiCaptureService/VideoPlaybackArea 直接依赖;WikiItem 被 WikiCaptureService/FrontmatterCodec/DurationBadge/VideoPlaybackArea/WikiGridCard/WikiDetailView 直接依赖;Design 被 DurationBadge/VideoPlaybackArea 依赖;WikiGridCard→DurationBadge、WikiDetailView→VideoPlaybackArea;无环。 -->

## Component Summary

| Component | Purpose | Depends On | Dependents | Entities Owned |
|---|---|---|---|---|
| BilibiliVideoLink ★ | 链接识别/归一/播放地址(纯函数) | — | MetadataFetcher, WikiCaptureService, VideoPlaybackArea | BilibiliVideoRef |
| MetadataFetcher | 唯一出网收口+B 站 API 分支 | BilibiliVideoLink | WikiCaptureService | BilibiliVideoInfo |
| WikiCaptureService | 收录编排+canonical 二次判重 | BilibiliVideoLink, MetadataFetcher, WikiItem | — | — |
| WikiItem | 条目值模型(增 author/duration/durationLabel) | — | WikiCaptureService, FrontmatterCodec, DurationBadge, VideoPlaybackArea, WikiGridCard, WikiDetailView | WikiItem |
| FrontmatterCodec | frontmatter 编解码(新键同步) | WikiItem | — | — |
| DurationBadge ★ | 卡片时长角标 | WikiItem, Design | WikiGridCard | — |
| VideoPlaybackArea ★ | 详情播放区三态 | BilibiliVideoLink, WikiItem, Design | WikiDetailView | — |
| WikiGridCard | 卡片容器 | DurationBadge, WikiItem | — | — |
| WikiDetailView | 详情容器 | VideoPlaybackArea, WikiItem | — | — |
| Design | 样式事实来源(增视频 token) | — | DurationBadge, VideoPlaybackArea | — |
| AgentManual | 代理手册(内容更新) | — | — | — |

## Entity Ownership

| Entity | Owning Component | Identifier | Attributes | References |
|---|---|---|---|---|
| BilibiliVideoRef | BilibiliVideoLink | bvid | bvid, aid, canonicalURL, playerURL | — |
| BilibiliVideoInfo | MetadataFetcher | bvid | title, coverURL, durationSeconds, ownerName, description | — |
| WikiItem | WikiItem | id | id, title, url, cover, description, author, duration, type, tags, status, note, body(未列既有字段以 CodeKB 为准) | — |

## External Dependencies

| Component | Dependency | Kind | Purpose |
|---|---|---|---|
| MetadataFetcher | Bilibili web API | third-party-api | 视频元数据(公开无鉴权) |
| VideoPlaybackArea | player.bilibili.com | third-party-api | 官方嵌入播放器 |
| WikiGridCard | Kingfisher | other | 封面下载缓存(既有) |

## Rationale

| Component | 为何是独立块 |
|---|---|
| BilibiliVideoLink | 纯函数零依赖,被三处消费,单独测试面;变更率=平台规则 |
| MetadataFetcher | 既有出网边界,扩展不破界(ADR-001) |
| WikiCaptureService | 既有编排点,判重语义只此一处(ADR-003) |
| WikiItem / FrontmatterCodec | 按 CodeKB 现役名分列:数据形状与编解码是两个变更面(字段增减 vs 键序格式) |
| DurationBadge | 随卡片视觉演进,与播放区变更率不同 |
| VideoPlaybackArea | 自带状态机与外部依赖(播放器),隔离 WebView 生命周期(ADR-002) |
| WikiGridCard / WikiDetailView / Design / AgentManual | 既有容器/样式/文档,只加挂点或内容 |

### Alternatives Rejected

独立 BilibiliVideoService、URLNormalizer 全局特判、常驻播放器池、新增 ItemType——见 decisions.md ADR-001/003/002/004。命名沿用 CodeKB 现役组件名,不再造「WikiItemModel/DesignTokens」类逻辑别名(评审 R-02)。
