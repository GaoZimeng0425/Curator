# 代码生成总结 — u3-inline-player

日期:2026-11-19。执行依据:code-generation-plan.md(8 步全勾);测试契约 custom(写而不跑,执行收口用户点名/build.sh 发布门)。设计真相:functional-spec v3 / frontend-components v3(C2 契约回签:仅 BV 形态可播;导航策略对齐 MarkdownHTML 先例;五态去向全钉)/ nfr-requirements(NFR-S1-S4、NFR-P1-P3)。

## 对抗评审修复(P2×1 + P3×5,2026-11-19 二轮)

| 项 | 修复 |
|---|---|
| P2 超时路径脱离主 actor | BilibiliPlayerCoordinator 显式 `@MainActor`(类级一处):closed/timeoutTask/onOutcome(父视图经它写 @State)全部钉死主 actor;startTimeout 内非分离 Task 继承主 actor 隔离,sleep 恢复后 timedOut() 的 stopLoading 与 @State 写入线程契约成立——断网超时(AC4.1.5 主场景)无跨线程竞争 |
| P3 注释矛盾 | Design.swift Font.unavailableText 注释删「白系」表述:13pt+调用侧统一 inkSecondary,有/无 cover 同色,浅色模式压暗可读性列眼验点(与实现零矛盾) |
| P3 httpRejected 眼验缺项 | 眼验点补第 9 条「真实拒绝页实测」(A3 信号集校准输入源:观察落点 didFail/timeout/200 拒绝页→定发射端接线方式) |
| P3 NFR-S2 与子框架放行张力 | security-requirements.md NFR-S2 补口径显式化一句:「不执行站外内容」指主框架——子框架与静态资源加载不限域(播放器功能前提),仅主框架受导航裁决约束 |
| P3 测试文案与断言不符 | testVideoSupport_BVDirectLink_IsPlayable 补 m.bilibili.com(带尾斜杠)与裸 host(bilibili.com 无 www)两类断言,宣称兑现 |
| P3 BilibiliVideoLink 注释佐证 | 无需动作(评审留痕认可) |

修复后复验:xcodebuild build + build-for-testing 双绿;swiftformat --lint 0 违规;swiftlint 0 error/零新类别;测试仍未执行。

## 做了什么

详情页内嵌播放器:五态播放区 + WKWebView 隔离封装 + 三纯函数判定 + 全套 play*/unavailable token。u1/u2 成果零触碰(仅 BilibiliVideoLink.swift 头注释按 C2 回签更正,零代码改动)。改动收在计划列名的 6 个文件(3 应用源码 + 1 测试新增,2 既有修改):

| 文件 | 变更 | 要点 |
|---|---|---|
| `Curator/Theme/Design.swift` | 修改 | Palette.playButtonScrim/playButtonForeground(黑40% scrim+白字独立 token,沿用 u2 R-04 原则)/unavailableScrim(黑40%)、Metrics.playAreaAspect(16:9)/playButtonSize(44)/playIconScale(1.06)/playAreaLogoSize(32)、Motion.playButtonHover(smooth 0.15)、Font.unavailableText(13pt)〔FR4 家族/NFR5〕 |
| `Curator/Views/Wiki/VideoPlaybackArea.swift` | 新建 | 文件头 `nonisolated enum VideoPlaybackLogic`:videoSupport(C2 回签三态)/shouldBecomeUnavailable(四输入)/allowsMainFrameNavigation(五轴,偏差与 C2 回签 2026-11-19 记入注释)+ NavigationOutcome(didFail/timeout/httpRejected/normal);视图五态:cover=KFImage+播放键 44pt hover 1.06、playing=原位换播放器、unavailable=压暗+文案+次要按钮、degraded=胶囊、无 cover 可播=胶囊「在 Curator 中播放」(M2 文案);「在 B 站打开」一律 LinkOpener 只开浏览器不变态(PR4.5);卸载=onChange(item.id) 归零+Esc 走浮层既有链路(注释钉链路)〔US4.1/US4.2/AC4.1.1-4.1.6〕 |
| `Curator/Views/Wiki/BilibiliPlayerView.swift` | 新建 | NSViewRepresentable+Coordinator;配置四项(JS 开/nonPersistent/独立实例不走正文池/首载 player.bilibili.com);decidePolicy 主框架裁决(站外 link-activation cancel+系统浏览器,非 link-activation 站外只拦死);didFailProvisional/didFail→.didFail 同步 stopLoading(评审 New-2);didCommit 取消超时;Task.sleep 取消型 10s 计时→.timeout;dismantleNSView→shutDown+stopLoading(PR4.3/NFR-P1/NFR-S1·S2·S4) |
| `Curator/Views/Wiki/WikiDetailView.swift` | 修改 | previewSection 顶部挂 VideoPlaybackArea(item:)——描述在页头、正文在其下,即「描述与正文之间」;hidden 渲染为空不占位〔AC4.1.1 挂点〕 |
| `Curator/Capture/BilibiliVideoLink.swift` | 修改 | 仅头注释:「bvid(fromDirect:) != nil → 可播」旧口径更正为 C2 回签版「仅 BV 形态可播;av 形态或 isShortLink → 退化」(回签承诺兑现,零代码改动) |
| `CuratorTests/InlinePlayerTests.swift` | 新建 | 14 用例:videoSupport 七类(BV/av/b23/ss番剧/live/非B站/nil)7 + allowsMainFrameNavigation 五轴(首载双断言/外部 link-activation/同域续载/非 bilibili 非 link-activation/首载后同域 link-activation+补充 b23.tv 站外与 host 缺失 fail-closed)5 + shouldBecomeUnavailable 四输入 1 + token 钉桩(44/1.06/16:9/10s 数值精确钉+Color·Font·Motion 引用存在性)1 |

## 关键决策

1. **三纯函数收在 VideoPlaybackArea.swift 文件头(计划口径),nonisolated enum VideoPlaybackLogic**:与 DurationBadge/MetaSegment 同模式(纯逻辑命名空间与视图分离),测试 @MainActor 直调零隔离摩擦。bvid 解析单源在 u1 `BilibiliVideoLink.bvid(fromDirect:)`——videoSupport 只做形态分流(BV 前缀→playable/av→degraded),不重复实现识别。
2. **allowsMainFrameNavigation 的两轴收敛**:首载后 link-activation 与非 link-activation 在「域判定」上同口径(站内放行/站外拦),返回值相同——isLinkActivation 保留在签名里供调用方分派处置(站外 link-activation 交系统浏览器 NFR-S2,站外非 link-activation 无用户手势语义只拦死不弹浏览器)与测试矩阵钉五轴。这是对「false 时 NSWorkspace 打开」调度简述的精确化:按 PR4.2/W1/NFR-S2 原文,浏览器只接 link-activation。
3. **httpRejected 通道已钉、未接线**:NavigationOutcome 四值齐全、shouldBecomeUnavailable 四输入全覆盖;协调器当前只发射 didFail/timeout——拒绝页信号集按 A3 构造期以真实样本校准(200 但拒绝页的判定需真实页面观察,且 NFR-S4 禁止读页面内容,采集方式属检查点回签项),枚举注释已记。
4. **失败即同步 stopLoading(评审 New-2)**:timedOut/reportFailure 先 `webView.stopLoading()` 再上抛 outcome——unavailable 态换入前迟到的起播不再出声;dismantle 再兜一道(卸载停播 PR4.3)。
5. **Esc 不自处理**:网格浮层 Esc 由 WikiSceneView 的 SceneKeyboardShortcuts 本地监视器收浮层(`\u{1B}` → detailPanelShown=false),浮层移除→播放区出树→dismantle→stopLoading,链路既有;onChange(of: item.id) 全态归零是第二道闸(详情本按 .id(item.id) 整树重建)。
6. **onOpenExternal 经 LinkOpener 注入**而非协调器直调 NSWorkspace:与 MarkdownBodyView.onOpenLink 同模式(测试可桩、系统接缝单点);「在 B 站打开」同样走 linkOpener(既有打开原链动作复用,PR4.5)。
7. **token 补充三个(计划枚举外)**:playButtonForeground(黑 scrim 白字独立 token——u2 评审 R-04 原则的对称应用)、playAreaLogoSize(32,封面失败退站点图标尺寸)、playAreaAspect(16:9)——服务「视图零魔法数」纪律;播放图标字号用 `playButtonSize * 0.4` 内联比例(SiteLogoView 芯片字母 0.56 的先例)。
8. **unavailable 文案色按设计原文取 inkSecondary**:规格钉「13pt 次要色口径」——无 cover 胶囊形态下显然正确;有 cover 的黑 scrim 形态下浅色模式的对比度属眼验点(见下),不在代码层自作主张改白。

## 编译结果(验证线,2026-11-19)

- `xcodegen generate`:新文件(VideoPlaybackArea.swift / BilibiliPlayerView.swift / InlinePlayerTests.swift)入工程 ✓
- `xcodebuild build -project Curator.xcodeproj -scheme Curator -destination 'platform=macOS'`:**BUILD SUCCEEDED** ✓
- `xcodebuild build-for-testing`(同参):**TEST BUILD SUCCEEDED**(只编译测试 bundle,不执行任何测试)✓
- `swiftformat --lint .`:0 违规(0/116 files require formatting)✓;`swiftlint lint`:0 error,新文件零 warning,触碰文件仅 HEAD 既有类别(Design.swift/WikiDetailView.swift 的 file_length·type_body_length·nesting,u2 基线已记录的同款)✓
- 测试**未执行**(AGENTS.md 2026-11-12 铁律;执行收口用户点名/build.sh 发布门)

## 编译问题与解法(过程记录)

1. **macOS 27 SDK 的 `load(_ url: URL)` 新重载仅 27+ 可用**:裸传 URL 时编译器优先选中新重载报 availability 错。改为显式 `URLRequest(url:)`(部署目标 15.0 的既有口径),注释记因。
2. **KFImage 链序**:`.placeholder/.onFailureView` 等 KFOptionSetter 修饰符必须在 `.resizable()` 转 View 之前调用(与 LinkPreviewImage 同链序),首版链序颠倒报「some View has no member placeholder」,调整后过。
3. swiftformat wrapIfStatementBodies:单行 if 体统一换行(格式化器自动修正,4 处)。

## 眼验点(检查点人工验证清单)

1. BV 直链视频条目(有 cover):详情页描述与正文之间出现 16:9 封面+中央 44pt 播放键(hover 放大 1.06);点击前 Activity Monitor 无新 WebView 进程(AC4.1.1/懒加载)。
2. 点击播放键:原位换入 B 站播放器并 autoplay;播放器内点站外链接→系统浏览器打开、库内不跳走;站内交互(点赞/弹幕开关)不出 WebView(AC4.1.2/AC4.1.3)。
3. 切条目/Esc(网格浮层):播放即刻停止、WebView 进程回收;切回同条目从封面态重来(AC4.1.4)。
4. 拔网线/断网点播放:约 10s 内转「该视频不支持站内播放」压暗封面+「在 B 站打开」;点击只开浏览器不变态(AC4.1.5)。**浅色模式下压暗封面上 13pt 次要色文案的可读性属重点观察项**(设计钉「次要色口径」,若对比度不足回签换白系——token 已就位可平移)。
5. 无 cover 的 BV 条目:单行胶囊「在 Curator 中播放」,点击直接起播;其失败形态=胶囊文案替换+同款按钮(W2)。
6. av 形态/b23 短链条目:单行胶囊「在 B 站打开」;非 B 站/番剧/直播条目:无播放区(US4.2/PR4.7)。
7. Tab 聚焦播放键(系统焦点环)/Enter 触发;VoiceOver 读「站内播放」(AC4.1.6/NFR5)。
8. 超时阈值 10s 的适切性(A3:真实网络下 player.html 到 didCommit 的耗时分布,眼验后可回签 VideoPlaybackLogic.commitTimeout 单点)。
9. **真实拒绝页实测**(A3 信号集校准的输入源,对抗评审 2026-11-19 补):取失效/删稿/仅登录可见等样本,经播放键走站内播放,观察落点是 didFail、timeout 还是 200 拒绝页——据此定 httpRejected 的发射端接线方式与信号集(采集受 NFR-S4 禁读页面内容约束,倾向导航行为特征),回签后补协调器发射与用例断言。

## 留给评审的注意点

- **调度简述「false 时 NSWorkspace 打开 targetURL」的精确化**:按 PR4.2/W1/NFR-S2 原文,浏览器只接「站外 link-activation」;站外非 link-activation(服务端重定向)无用户手势语义,只 cancel 不弹浏览器(防自动弹 tab)。若评审要求无条件交浏览器,改 decidePolicy 一处即可(纯函数不变)。
- **httpRejected 未接线**(A3 构造期校准的诚实处理):枚举+判定函数四输入已钉,协调器发射端等真实拒绝页样本到位后补;采集方式受 NFR-S4(不读页面内容)约束,可能落点为导航行为特征而非内容嗅探,建议检查点讨论。
- **bvid 仅随 playing 携带、点击时现场解析**(不缓存):条目 url 若被 agent 改写,重进播放区自然重判;代价是每次点击一次 URL 解析(纯内存,可忽略)。
- **子框架导航放行**:decidePolicy 只裁主框架(PR4.2 钉的是主框架),子框属播放器页内部内容(NFR-S4 呈现口径);若评审要求子框同域限制,加一个非主框架分支即可。
- **unavailable 无 cover 形态的按钮用轻量 LinkButtonStyle**(与胶囊行内文案同密度,M2「直接呈现单行」口径),有 cover 形态用 SecondaryButtonStyle(M2 状态C「既有次要按钮」)——两种形态按密度分档,规格未逐字钉胶囊内按钮样式,评审可裁。
