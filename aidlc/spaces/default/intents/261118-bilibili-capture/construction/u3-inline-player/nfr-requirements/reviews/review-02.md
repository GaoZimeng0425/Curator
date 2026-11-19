## Review

**Date:** 2026-11-19T05:32:58Z
**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no

评审对象:HEAD d61cc06,construction/u3-inline-player/nfr-requirements 四件修订版(目录为未入库工作区内容,按评审时快照绑定)。对抗核对:R-01 真修——S1 正文改「首载仅 player.bilibili.com(https,ATS);后续主框架导航裁决=allowsMainFrameNavigation 纯函数(外部 link-activation 拦截交系统浏览器;*.bilibili.com 非 link-activation 续载放行——与 functional-spec PR4.2 同口径)」,与 functional-spec.md:25-28(W1)/PR4.2 逐条比对一致(外部=非 player.bilibili.com 承 PR4.2 定义,续载放行格正是上轮所争格),验证行同步为三轴矩阵+眼验,先例判别结构经 MarkdownHTML.swift navigationDecision(NavigationDecision 三值、link-activation 判别)复核成立;R-02 三条验证行补齐、P3 去 u2 引用自含(SwiftUI+Kingfisher 既有链路),计时器约束「仅 playing 态存在,进入 unavailable/卸载即取消」与 W1 didCommit/视图移除取消口径相容且与 functional-design 上轮「转态停载」New finding 同向;R-03 NFR2 侧达标(去 W2,附 NFR-S2「拦截不跳走」属可辩护的不阻断属性,不另立),NFR5 侧未按 required action 改指 frontend-components,错位映射换对象复发(见 New findings)。其余通过项同上轮复核不变:C2 回签一致、tech-stack 零新依赖合 T7/NFR6、T2/T7/T8 引用经 requirements.md:63 核实。新攻击点三条均 Minor(验证清单完备性与映射精确性),无 Critical/Major 未决,READY。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | security-requirements.md:7-8(NFR-S1) | S1 正文「仅加载 player.bilibili.com」与验证断言「非 player 域主框架导航被拦截」按字面与 functional-spec.md:25-28(W1)/PR4.2 直接冲突:W1 明确「非 link-activation 且目标为 *.bilibili.com → allow」(player.html 重定向续载预案,先前评审 Major-3 产物),即 www.bilibili.com 等非 player 域主框架续载应放行;照 S1 字面写 code review 断言或用例矩阵会拦截该续载,构造期断言与 allowsMainFrameNavigation 钉桩必有一边写错 | S1 改精确口径:「首载仅 player.bilibili.com(https);非 player 域主框架 link-activation 拦截交系统浏览器;*.bilibili.com 非 link-activation 续载放行(对齐 W1/PR4.2)」,正文与验证行同步 | Resolved (reviewer) |
| R-02 | Minor | performance-requirements.md:17(NFR-P3)、security-requirements.md:17(NFR-S3)、:21(NFR-S4) | 三条缺显式「验证:」口径(P1/P2/S1/S2 均有,属遗漏);且 P3 以「等同 u2 口径」为基准引用平行单元而非上游,本轮及后续审计不可校验 | 补验证行:P3=用户眼验(三态均无 WebView 参与)+断言 cover 态无 WKWebView 引用;S3=code review 断言(播放路径无 FileStore 调用、无出网 API);S4=code review 断言(无 WKUserScript 注入、无 evaluateJavaScript/页面内容读取);P3 基准改为自含描述(SwiftUI+Kingfisher 既有链路)去 u2 引用 | Resolved (reviewer) |
| R-03 | Minor | traceability.json:7-8 | NFR5 目标挂 NFR-S2(外链拦截)是错误映射——外链拦截属安全域(上游 C2/先例/T8),与无障碍无关,NFR5 真实承载是 frontend-components「键盘/无障碍」节+PR4.6;NFR2 目标「+W2」牵强(W2 是 av/b23 存量形态退化,非故障降级面) | NFR5 目标改指 frontend-components 键盘/无障碍节(PR4.6 保留);NFR2 目标收窄为 PR4.4/PR4.5 | Unresolved |
| R-04 | Minor | traceability.json:7(NFR5 行) | target 双重错位:「PR4.6(键盘可达/44pt 触达/播放键标签)」——PR4.6 无「播放键标签」,accessibilityLabel「站内播放」在 frontend-components 键盘/无障碍节;「NFR-S4(状态不只靠颜色:unavailable 有文案)」——NFR-S4 是第三方内容边界(零注入/零 DOM 读取),不承载「状态不只靠颜色」,该子项真实载体是 frontend-components unavailable 文案(W2/PR4.5 形态);照此 traceability 审计 NFR5 会落到不含该要求的条目 | NFR5 target 改指 frontend-components 键盘/无障碍节(键盘可达/44pt/accessibilityLabel/状态不只靠颜色文案);PR4.6 可保留引用,去 NFR-S4 | New |
| R-05 | Minor | security-requirements.md:23(NFR-S4 验证行) | 断言清单仅「零 evaluateJavaScript 调用、零页面 DOM 读取」,R-02 指定的「无 WKUserScript 注入」缺失——WKUserContentController addUserScript/add 是 macOS WebView 脚本注入主通道,evaluateJavaScript 断言拦不住它,正文「App 不注入 JS」验证不完备 | 断言清单补「零 WKUserScript 注入、零 userContentController handler 注册」 | New |
| R-06 | Minor | security-requirements.md:8(NFR-S1 验证行) | 矩阵轴名「同域续载」与正文「*.bilibili.com 非 link-activation 续载放行」口径不一:同域严格读=同 host(player.bilibili.com),构造期按轴名窄化用例会漏掉 R-01 所争的 www.bilibili.com 等跨 host 续载格(functional-spec L84 权威矩阵=link-activation×目标域) | 轴名改「*.bilibili.com 续载」或括注 PR4.2 域定义 | New |

> R-01 Reviewer note: S1 正文+验证行同步改精确口径(security-requirements.md:7-8):首载钉 player.bilibili.com、后续导航裁决交 allowsMainFrameNavigation 纯函数、*.bilibili.com 非 link-activation 续载显式放行,与 W1/PR4.2 及 frontend-components L24 函数签名一致,构造期断言与钉桩不再互斥;验证行矩阵轴名「同域续载」措辞压缩另立本轮 New finding

> R-02 Reviewer note: P3 自含化(去 u2 引用)+验证行(cover 态无 WebView 断言、diff 仅 item/状态驱动、计时器仅 playing 态);S3 断言清单全(零 Authorization/Cookie、零 FileStore、纯函数零 IO);S4 验证行已补但清单缺「零 WKUserScript 注入」一项,另立本轮 New finding;P3 建议中的眼验项由检查点常规眼验覆盖,可接受

> R-03 Reviewer note: NFR2 侧达标:去 W2 收窄为 PR4.4/PR4.5(附 NFR-S2 属可辩护的「拦截不跳走」不阻断属性);NFR5 侧未执行 required action——未改指 frontend-components 键盘/无障碍节,改为挂 NFR-S4 且括注内容与 S4 实际条款不符,错位映射换个对象复发,残项另立本轮 New finding
