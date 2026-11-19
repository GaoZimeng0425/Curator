# 需求 — bilibili-capture

## Intent Analysis(意图分析)

上游:意图声明(`ideation/intent-capture/intent-statement.md`,亲答 Q1-Q9)、范围文档(`ideation/scope-definition/scope-document.md` S1-S7)、CodeKB(`codekb/Curator/` 2026-11-18)、团队实践(`inception/practices-discovery/team-practices.md`)。

目标:把「收藏 B 站视频」补成完整闭环——**收得全**(元数据齐全+判重归一)+**能回看**(详情页内嵌播放器)。这是对既有收录管线的增量扩展(复刻 GitHubRepoDetection 的站点 API 分支先例),不是新系统。

## Functional Requirements(功能需求)

### FR1 B 站视频识别与 URL 规范化(S1)

- **FR1.1** 识别 B 站视频链接:`bilibili.com`/`www.bilibili.com`/`m.bilibili.com` 的 `/video/BV…` 与 `/video/av…` 路径,以及 `b23.tv` 短链任意路径。
- **FR1.2** b23.tv 短链经既有重定向口径(≤5 跳、小字节封顶)解析到最终视频页地址;解析失败保留原始 URL 收录,不阻断。
- **FR1.3** av 号经视频接口解析出 bvid;canonical 统一归一为 `https://www.bilibili.com/video/<bvid>`。
- **FR1.4** 番剧/影视(ss/ep)与直播(live.bilibili.com)不识别,回落既有通用收录路径(边界 Q7)。

### FR2 元数据补齐(S2)

- **FR2.1** 对识别命中的链接,经 B 站公开视频接口一次获取:标题、封面(pic)、时长(duration,秒)、UP 主(owner.name)、简介(desc)。
- **FR2.2** 封面图床 http 地址统一升 https 后写入条目 `cover` 字段(ATS 合规)。
- **FR2.3** 时长写入 `duration`(秒,整数),UP 主写入 `author`;两字段为通用视频字段,存量条目缺省为 nil。
- **FR2.4** 调用方(扩展/MCP)显式传入的同名字段优先,接口结果只补空缺(与 og:description 同口径)。
- **FR2.5** 接口 `code=-404`(视频已删)按既有「链接已死」拒收口径处理;其它任何失败(网络/限流/形状不对)回落通用 HTML 抓取,条目照收(元数据可能残缺)。
- **FR2.6** 简介截断与既有 og:description 同口径(空白折叠、500 字符)。

### FR3 判重归一(S3)

- **FR3.1** canonical BV 地址参与条目 id 派生:同一视频无论经 b23 短链还是 BV/av 长链收录,派生同一 id。
- **FR3.2** 二次判重:原始 URL 快速判重未命中、canonical 判重命中既有条目时,返回 `.existing`(含既有定位),不新建。
- **FR3.3** `URLNormalizer` 与存量条目 id 不受任何影响(归一逻辑只存在于 B 站分支内部)。

### FR4 详情页回看 · 内嵌播放器(S5,Q9 形态拍板)

- **FR4.1** 视频条目详情页在描述与正文之间呈现 16:9 播放区:远程封面(Kingfisher,失败退站点图标)+ 中央播放键,懒加载(不点击不起 WebView)。
- **FR4.2** 点击播放键原位换入 B 站官方嵌入播放器(WKWebView,autoplay 起);进度/音量/全屏为播放器自带。
- **FR4.3** 播放器内主框架导航只放行首载,外链交系统浏览器(沿用 MarkdownHTML 先例);切换条目或收起浮层(Esc)即卸载 WebView、停止播放。
- **FR4.4** 播放器加载失败或明确拒绝时,封面压暗并显示「在 B 站打开」回退按钮(即既有打开原链动作);判定在点击后按结果进行,不收录时预检。
- **FR4.5** 存量条目兼容:item.url 现场可解出 BV 的,播放键可用;仅存 b23 短链 url 的条目,播放区退化为「在 B 站打开」(不现场出网解析,不猜)。

### FR5 呈现层(S6)

- **FR5.1** 网格卡片封面图加载成功后,右下角显示时长角标(monospacedDigit,格式 `mm:ss` / `h:mm:ss`);无 duration 字段或封面处于占位/失败态时不显示。
- **FR5.2** 详情页 meta 行追加 UP 主名与时长;列表模式与网格浮层共用同一详情页,行为一致。
- **FR5.3** 新增视觉元素(角标/播放键/播放区)样式全部进 `Design.swift` token,视图层零魔法数(DESIGN.md §0)。

### FR6 入口透明(S7)

- **FR6.1** 快捷收录面板、HTTP 通道(扩展/分享)、MCP `create` 三入口提交 B 站链接时自动经 FR1-FR3,各入口零改造。
- **FR6.2** `AgentManual` 增补说明:B 站链接(含 b23.tv)自动规范化与补全,agent 无需特殊处理。

## Non-Functional Requirements(非功能需求)

- **NFR1** 出网纪律:B 站分支全部出网经既有唯一收口(GET-only、请求级 8s/资源级 15s、字节封顶、重定向 ≤5 跳)——CodeKB `architecture.md` 收录链路约束。
- **NFR2** 降级可用性:任一外部依赖故障(B 站接口/短链解析/图床/播放器)不得阻断收录,按降级矩阵回退(`feasibility-assessment.md`)。
- **NFR3** ATS 合规:出网与图床仅 https。
- **NFR4** 播放器内存:WebView 懒加载、按需销毁,不常驻、不进复用池。
- **NFR5** 无障碍:播放键键盘可达(Tab+Enter);角标为装饰性信息(时长已以文字呈现于详情 meta 行);状态表达不只靠颜色。
- **NFR6** 测试:契约用例与实现同批交付、默认不执行(团队实践 Testing Posture,AGENTS.md 2026-11-12 口径);验证线=xcodegen+build 编译过+用户眼验。

## Constraints(约束)

沿用 `feasibility/constraint-register.md` 全部条目:T1 出网收口、T2 ATS、T3 md 事实来源/FileStore 唯一写盘、T4 ItemType 闭集(视频特化走独立键)、T5 样式零魔法数、T6 构建配置经 project.yml+xcodegen、T7 零新增第三方依赖、T8 播放器 WebView 开 JS 独立实例;O1 单人节奏、O2 测试执行口径;R1 平台条款低风险口径。

## Assumptions(假设)

- **A1** B 站公开视频接口持续无鉴权可用(2026-11-18 实测;意图声明假设已 Accept)。
- **A2** 封面图床 https 可用(ATS)。
- **A3** 官方嵌入播放器对普通视频可用;「不可用」的具体判定信号在构造阶段实测校准。

## Out of Scope(排除项,意图 Q7/Q8 亲答)

番剧/影视(ss/ep)与直播;YouTube 等其它视频站(字段保持通用,渲染后续可扩);视频离线缓存/下载;弹幕/评论/点赞等社区数据;多 P 分集拆条(统一归 BV 根);新增第三方依赖。

## Open Questions(开放问题)

- **OQ1** 嵌入播放器「不可用」的判定信号(错误页特征/超时阈值)——功能设计阶段以真实样本校准,不阻塞需求。
