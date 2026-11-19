## Review

**Date:** 2026-11-19T05:22:26Z
**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | construction/u3-inline-player/functional-design/functional-spec.md > W1 判定树(L15-17)、已记录偏差(L6-8);对照 inception/contract-design/contract-summary.md > C2「u3 三态判定(钉死)」;Curator/Capture/BilibiliVideoLink.swift > L7-8 类型文档注释 | v2 把可播判据收窄为「仅 BV 形态」,但 C2 钉死的消费侧判定是「bvid(fromDirect:) != nil → 可播(构造 playerURL)」——av 形态返回非 nil,按契约原文仍属可播,v2 判定与之直接冲突,恰落入 C2 自述的破坏性类别(「函数签名与三态判定语义变更=破坏性,需回契约阶段重签并同步组件目录」);「已记录偏差」只覆盖 AC4.2.1 故事层偏差,契约层偏差、回签动作、u1 已落地代码注释(仍钉旧三态口径)的同步均未提及;偏差论证只引 C2「钉死其返回形态」半句,回避了判定语义半句 | 偏差节补记 C2 三态判定语义的契约级变更:附修订文本、回签与组件目录同步计划;检查点与 u1 对齐 BilibiliVideoLink.swift 文档注释(L7-8)的同步修正 | Resolved (reviewer) |
| R-02 | Major | construction/u3-inline-player/functional-design/functional-spec.md > W1 unavailable 判定(L22-24)、状态机 mermaid 转移标签(L58)、契约测试钉桩面(L69);对照 inception/requirements-analysis/requirements.md > FR4.4/OQ1/A3 | FR4.4/AC4.1.5 要求「加载失败或明确拒绝」皆转 unavailable,但钉桩输入枚举仅 didFail/timeout/正常——加载成功渲染的拒绝页(HTTP 200)落在「正常」输入,mermaid 转移标签写了「拒绝」却无对应输入 case,按钉桩面该分支不可实现;且 OQ1 原文是「功能设计阶段以真实样本校准」,规格写「构造期…校准(OQ1)」实际依据为 A3「构造阶段实测校准」,需求内 OQ1↔A3 阶段口径冲突未披露,10s 阈值亦未经任何样本校准即钉死 | 导航结果枚举预留拒绝页信号位(主框架 URL/响应特征等,具体判据构造期以真实样本定)并同步钉桩面;或显式列为构造期待钉开放项,并提请检查点裁定 OQ1 与 A3 的阶段冲突及 10s 阈值依据 | Resolved (reviewer) |
| R-03 | Major | construction/u3-inline-player/functional-design/frontend-components.md > BilibiliPlayerView 导航 policy(L25);functional-spec.md > W1(L21)/PR4.2;对照 Curator/Views/Wiki/MarkdownHTML.swift > navigationDecision(L109-123) | FR4.3/PR4.2 自称「沿用 MarkdownHTML 先例」,但先例的实际机制是三分类:非用户激活导航仅重定向续载(isPendingDocumentLoad)放行、其余静默 cancel,只有用户激活(isLinkActivation)的外链才交系统浏览器;u3 钉的「首个主框架导航 allow,后续主框架导航 cancel+回调外链开浏览器」既无用户激活过滤(播放器自发 JS 跳转/元刷新会自行弹出系统浏览器,超出 AC4.1.3「点击外链」触发面),也不放行首载内重定向链(若发生 302 续载,按字面被 cancel 并弹浏览器,核心播放路径即断;2026-11-19 实测直链 player.html 返回 200 无重定向,该分支为条件性风险,但策略与所引先例语义不一致是事实) | 按先例改三分类:首载及其重定向续载 allow;用户激活的外链 cancel+交系统浏览器;其余主框架导航静默 cancel;或显式记录有意偏离及理由 | Resolved (reviewer) |
| R-04 | Minor | construction/u3-inline-player/functional-design/functional-spec.md > 状态机 mermaid(L60) | degraded 点击语义在 functional-spec 内唯一载体是错误转移:「degraded --> [*]: 点击=打开原链(浏览器,不变态)」箭头指向终态(=销毁)与自标签「不变态」自相矛盾(unavailable 同语义用的是自环),且 degraded 独缺切条目/Esc 的 [*] 转移(仅靠 text fallback「全态销毁」兜底);W1/W2/PR 表均未覆盖 degraded 点击,正确表述只在 frontend-components | 改为 degraded --> degraded 自环(点击=开浏览器不变态)并补 degraded --> [*]: 切条目/Esc;PR 表补一行 degraded 点击语义 | Resolved (reviewer) |
| R-05 | Minor | construction/u3-inline-player/functional-design/functional-spec.md > W1(L17)与契约测试钉桩面(L68) | 判定树第三分支括注「(item.url 非 B 站/nil)」遗漏 B 站内非视频页:番剧 ss/ep、live.bilibili.com、专栏等经 bvid(fromDirect:)=nil 且非 b23,同样落 hidden(C2「两者皆否→不呈现」的真实覆盖面);钉桩面五类样本(BV/av/b23/非 B 站/nil)亦无此类,而这恰是最易误判的「B 站却返回 nil」场景 | 括注改为「非 B 站/nil/B 站非视频页(ss/ep、live 等)」;钉桩面样本补第六类 | Resolved (reviewer) |
| R-06 | Minor | construction/u3-inline-player/functional-design/functional-spec.md > 已记录偏差(L8) | 两处审计性失真:「新建条目经 u1 已全部 canonical 为 BV,不受影响」过强——FR2.5 接口其它失败(网络/限流/形状不对)回落通用抓取「条目照收」,av 长链在该路径下可能以原始 av URL 落库(同样退化,行为无损但结论句失真);「(评审 Major-2,审计在案)」所引上轮评审因文件格式不合格未落盘,编号悬空不可追溯 | 改述为「新建条目主干 canonical 为 BV;C3 失败回落路径可能留 av 原链,同样退化」;评审引用改为日期或本轮评审编号 | Unresolved |
| R-07 | Minor | construction/u3-inline-player/functional-design/frontend-components.md > VideoPlaybackArea Description(L10) | 写「16:9 播放区四态」却列出 hidden/degraded/cover/playing/unavailable 五态,系 v1 残留计数,与 v2「五态统一命名」的修复声明相抵触 | 改「五态」 | Resolved (reviewer) |
| R-08 | Minor | construction/u3-inline-player/functional-design/frontend-components.md > Design token 新增(L31);对照 inception/refined-mockups/mockups.md > M2 | M2 已钉的播放键圆形背景(黑 40% scrim)与 unavailable 文案规格(13pt 次要色)未列入 token 新增清单、也未映射既有 token——FR5.3/T5「新增视觉元素样式全部进 Design token、视图层零魔法数」口径下,播放键背景与 unavailable 文案最易被直接写死字面量 | token 清单补两项归属:播放键背景 scrim(若显式复用 Palette.unavailableScrim 则写明)与 unavailable 文案字号(新增或映射既有 Fonts token) | Resolved (reviewer) |
| R-09 | Minor | construction/u3-inline-player/functional-design/frontend-components.md > BilibiliPlayerView 销毁(L26) | 「父视图移除即 deinit(WKWebView 实例随 SwiftUI 生命周期)」是无机制支撑的断言:SwiftUI 下 NSViewRepresentable 的视图移除不保证即时释放(configuration/处理器闭包可形成滞留),NFR4「按需销毁不常驻」缺少可验证的销毁钩子 | 钉死 dismantleNSView(或等效)中 webView.stopLoading()/清理回调 的销毁动作,作为 NFR4 验收点写入组件规格 | Resolved (reviewer) |
| R-10 | Minor | construction/u3-inline-player/functional-design/functional-spec.md > W1(L18-19/L22-24)与 W2(L35);frontend-components.md > unavailable(L17) | 无 cover 可播条目只定义了 cover 态退化(单行胶囊「站内播放」),该类条目点击播放失败进 unavailable 时规格仍写「封面+scrim+文案+按钮」——无封面时布局未定义(是否占 16:9、底图用什么) | 补一句无 cover 条目 unavailable 的形态(如单行胶囊+文案+「在 B 站打开」,不占 16:9) | Resolved (reviewer) |
| R-11 | Minor | functional-spec v3 导航矩阵(L25-28、L84) | link-activation×域矩阵两格(非 bilibili 域非 link-activation、首载后同域 link-activation)未显式写值;「站内跳转放宽(*.bilibili.com 续载 allow)」相对 MarkdownHTML 先例的偏差未记 | 矩阵补全两格;放宽偏差随 u3 代码生成在 allowsMainFrameNavigation 注释记录 | New |
| R-12 | Minor | functional-spec v3 unavailable 判定(L29-33) | 进入 unavailable 时 WebView 停载未钉(timeout 后迟到起播有声残留) | 转态时 webView.stopLoading() 钉入 BilibiliPlayerView 规格(随代码生成吸收) | New |
| R-13 | Minor | frontend-components v3 cover 退化胶囊文案(L15) | 「站内播放」与线框 M2「在 Curator 中播放」混同 | 代码生成时统一为线框文案 | New |

> R-01 Reviewer note: v3 判定树单口径 BV 形态(L19);契约回签节补记 C2 三态判定修订文本、contract-summary C2 段同步、u1 BilibiliVideoLink 头注释更正记入 source-manifest(L6-8),av 偏差随 AC4.2.1 偏差节显式化

> R-02 Reviewer note: unavailable 判定四输入枚举 didFail/timeout/httpRejected/normal(L29-33、PR4.4);校准归 A3 构造期、OQ1「功能设计期校准」表述被 A3 取代的冲突已披露,阈值与信号集构造期标定、规格只钉通道与函数形状

> R-03 Reviewer note: allowsMainFrameNavigation 纯函数按 link-activation×域矩阵判别(L25-28、frontend-components L24);player.html 直链 200 零重定向复测属实,重定向分支降为条件性预案;矩阵两格未显式写值另立本轮 New finding 1

> R-04 Reviewer note: degraded 转移矛盾已修:mermaid note「点击=打开原链(浏览器),保持 degraded」+补 degraded --> [*]: 切条目/Esc(L71-77);PR4.5 补 degraded 点击语义

> R-05 Reviewer note: 判定树括注补「含 ss/ep/live」(L21);钉桩样本补 ss 番剧页/live(L82)

> R-06 Reviewer note: v3 勘误仍写「新收录仅 B 站来源归 BV」且偏差节正文「一律 canonical 为 BV」旧措辞保留仅括注勘误——C3 失败回落路径下 B 站来源亦可能以 av 原链落库,结论句仍失真;随 u3 代码生成吸收改述为「主干 canonical 为 BV;C3 失败回落可能留 av 原链,同样退化」

> R-07 Reviewer note: frontend-components v3 改「五态」口径(L3、L10)

> R-08 Reviewer note: Design token 补 Palette.playButtonScrim(black 0.4)与 Typography.unavailableText(13pt 次要色,复用 detailSecondary 口径)(frontend-components L29)

> R-09 Reviewer note: static dismantleNSViewCoordinator → webView.stopLoading() 钉入 BilibiliPlayerView 规格(frontend-components L25),卸载节/PR4.3 同步(L34);unavailable 转态停载另立本轮 New finding 2

> R-10 Reviewer note: 无 cover 条目 unavailable 形态钉为胶囊行内文案替换「该视频不支持站内播放」+同款按钮,不占 16:9(L44、frontend-components L17)
