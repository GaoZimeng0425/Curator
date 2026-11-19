# 可行性评估 — bilibili-capture

## 结论

**可行,低风险**。五项能力全部落在既有架构先例内,无需新依赖、无需改动存储契约;唯一需要实测验证的是嵌入播放器对全部目标视频的可用性(已设计降级)。

对应意图声明的问题定义(收得全 + 能回看,`ideation/intent-capture/intent-statement.md`)。

## 技术可行性(逐能力)

### 1. 元数据抓取(收得全)

B 站公开 web API(x/web-interface/view)2026-11-18 实测:无鉴权,一次返回 title/pic(封面图床)/duration(秒)/owner.name(UP 主)/desc/bvid;已删视频返回 code -404。仓库已有完全同构的先例——`MetadataFetcher` 的 GitHubRepoDetection 分支(API 分支 + 失败回落通用 HTML 抓取),B 站分支照此复刻,出网继续经 `get()` 唯一收口(GET-only/两层超时/字节封顶)。结论:可行。

### 2. b23/BV 判重归一(收得全)

现状 canonicalKey 直接取原始 URL,b23 短链与 BV 长链同视频成两条。方案:收录时识别 B 站视频 URL(b23.tv 重定向解析 ≤5 跳拿到最终 BV/av 地址,小字节封顶即可)→ 归一为 canonical BV 地址 → 以 canonical 重新派生 id 做二次判重 → 命中即 existing,未命中则以 canonical URL 落盘。URLNormalizer 本身不动,存量条目 key 不受影响。结论:可行。

### 3. 字段扩展(author/duration)

WikiItem 增 `author: String?`、`duration: Int?`(秒),FrontmatterCodec 编解码三处同步;存量文件无这两个键时解码为 nil,未知键本就有 FrontmatterExtra 兜底,向前向后兼容。结论:可行。

### 4. 详情页内嵌播放器(能回看,用户已拍板形态 [Q9])

官方嵌入地址 player.bilibili.com(https)加载 WKWebView。要点:播放器必须开 JavaScript——正文渲染的 WebView 复用池是关 JS 的,不能复用,需独立配置实例;导航拦截策略沿用 MarkdownHTML 先例(只放行首载,外链交系统浏览器);懒加载(封面 + 播放键,点击才换入 WebView)避免每条视频常驻 web 进程。结论:可行,构造阶段需真机眼验播放/全屏/音量交互。

### 5. 封面/时长呈现

cover 字段与网格封面图源优先级(本地 image > cover > 页面预览图)均已存在,API 的 pic 直接落 cover(图床 http 统一升 https,满足 ATS);时长角标为封面区 overlay,样式 token 进 Design.swift(视图层零魔法数)。结论:可行。

## 关键不确定性

- 嵌入播放器对「充电专属/登录墙」类视频可能拒绝播放——第一版边界已排除番剧影视直播,普通视频预期可用;不可用时回退「打开原链」交互。
- 公开 API 无 SLA,字段/风控可能变化——降级路径完备(见下),不阻断收录。

## 降级矩阵

| 故障点 | 行为 |
|---|---|
| view API 失败/限流 | 回落既有通用 HTML 抓取路径,条目照收(元数据残缺) |
| API 返回 -404(视频已删) | 沿既有「链接已死拒收」口径,不落域名壳条目 |
| b23 短链解析失败 | 保留原始 URL 收录,判重退化为现状 |
| 嵌入播放器不可用 | 详情页回退「打开原链」按钮,其余功能不受影响 |
| 封面图床失败 | Kingfisher 失败回退站点图标(既有行为) |
