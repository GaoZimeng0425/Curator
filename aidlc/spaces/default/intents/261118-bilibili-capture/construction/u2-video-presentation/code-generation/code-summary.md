# 代码生成总结 — u2-video-presentation

日期:2026-11-19。执行依据:code-generation-plan.md(7 步全勾);测试契约 custom(写而不跑)。设计真相:functional-spec v2 / frontend-components v2(挂点=新增 onLoaded+@State;显隐判据=durationLabel 非 nil;meta 行=段模型+metaMono)。

## 做了什么

纯呈现层:网格卡时长角标 + 详情 meta 行视频段 + 全套 design token。零网络、零存储写、u1 成果(WikiItem.durationLabel/author、MetadataFetcher、WikiCaptureService)零触碰。改动收在计划列名的 5 个文件(4 应用源码 + 1 测试):

| 文件 | 变更 | 要点 |
|---|---|---|
| `Curator/Theme/Design.swift` | 修改 | Palette.durationBadgeScrim(黑 60%)/durationBadgeForeground(白,评审 R-04)、Radius.durationBadge(4)、Metrics.durationBadgePaddingH(6)/PaddingV(2)/Inset(8)、Font.metaMono(12pt monospacedDigit,与 detailMeta 同字号仅数字渲染差异——评审 N-01)〔FR5.3〕 |
| `Curator/Views/Wiki/DurationBadge.swift` | 新建 | `nonisolated enum DurationBadge.shouldShow(durationLabel:imageLoaded:)` 纯函数(PR5.1 判据单源)+ `DurationBadgeView` 胶囊(判据不满足渲染为空);样式全走 Step1 token,accessibilityHidden(PR5.2)〔US5.1/AC5.1.1-5.1.3〕 |
| `Curator/Views/Wiki/WikiGridCard.swift` | 修改 | LinkPreviewImage 增 `onLoaded: (() -> Void)?`(KFImage onSuccess 置发,缓存命中同算成功;默认 nil 既有调用点零破坏——评审 R-01);卡片持 `@State imageLoaded`、`onChange(of: previewSource)` 图源变更重置 false(评审 N-02 防悬挂);角标 overlay 封面右下 inset 8〔US5.1〕 |
| `Curator/Views/Wiki/WikiDetailView.swift` | 修改 | 文件作用域 `nonisolated enum MetaSegment`(.author/.duration)+ 纯函数 `metaSegments(item:)`(空白 author 折缺席);meta 行 ForEach 追加段,author=detailMeta、时长=metaMono,「 · 」连接(抽 metaSeparator 单源,既有两处内联分隔符等价收拢)〔US5.2/AC5.2.1-5.2.2,评审 N-01〕 |
| `CuratorTests/VideoPresentationTests.swift` | 新建 | 12 用例:shouldShow 矩阵 4 + 0 秒端到端口径 1(经 u1 durationLabel=nil 天然覆盖,只钉合并行为不重复 u1 格式表)+ metaSegments 四态 4 + 空白 author 1 + token 钉桩 2(Metrics 值断言 / Color·Font 存在性) |

## 关键决策

1. **显隐判据单源在纯函数,视图只认输入**:`shouldShow(durationLabel:imageLoaded:)` 收在 `DurationBadge` 枚举命名空间(nonisolated,零 UI 依赖);`DurationBadgeView` 内部经它 gate(if let 绑定后判定,无强解包),卡片 overlay 不再重复判据——测试矩阵即挂点行为契约,图源变更重置后落入 imageLoaded=false 分支自然覆盖(N-02 的可测锚点,测试文件头有状态机注释)。
2. **onLoaded 走 KFImage onSuccess**:Kingfisher 的 onSuccess 对网络下载与缓存命中都回调(ImageBinder 四处成功路径统一走 onSuccessDelegate),满足「成功置发一次」;占位/失败(onFailureView/logo 分支)不触发。KFOptionSetter 协议 @MainActor,与卡片 @State 写入同 actor,无隔离跳变。
3. **重置挂在 previewSource 值变化而非 item**:抽 `previewSource` 计算属性(onLoaded 取值与 onChange 判据同一来源,防两处分叉);PreviewSource Hashable,cover 补/清/换页均触发重置,source→nil 也触发。
4. **MetaSegment 放文件作用域 + nonisolated**:纯值(与 WikiItem 同口径),测试 @MainActor 直调无隔离摩擦;列表详情与网格浮层本就共用 WikiDetailView(WikiSceneView 仅注入 detailInFloatingPanel 环境开关),AC5.2.2 不分叉实现、零新增代码面。
5. **author 空白串折缺席**:与卡片 summary 的「去首尾空白后为空即无」同口径;durationLabel 的 0/负保护是 u1 既有职责,呈现层不重复判。
6. **token 测试的诚实口径**:Color/Font 不暴露分量,运行期值断言不可靠——Metrics 数值精确钉(4/6/2/8,线框 M1/design-system-mapping),Color 钉黑白不混淆底线断言 + Font 引用存在性(编译期),字号一致性钉在 Design.swift 注释与代码走查。
7. **metaSeparator 等价收拢**:既有两处内联 `Text("·")` 分隔符抽为私有计算属性,样式逐字等价(同色值同透明度 token),为 ForEach 追加段复用——属本行内的等价重构,不动其它代码。

## 编译结果(验证线,2026-11-19)

- `xcodegen generate`:新文件(DurationBadge.swift / VideoPresentationTests.swift)入工程 ✓
- `xcodebuild build -project Curator.xcodeproj -scheme Curator -destination 'platform=macOS'`:**BUILD SUCCEEDED** ✓
- `xcodebuild build-for-testing`(同参):**TEST BUILD SUCCEEDED**(只编译测试 bundle,不执行任何测试)✓
- `swiftformat --lint .`:0 违规(0/113 files require formatting)✓;`swiftlint lint`:0 error,触碰文件零新 warning 类别(Design.swift/WikiDetailView.swift 的 file_length·type_body_length·nesting 为 HEAD 既有类别,已用 HEAD 基线 lint 对照核验:WikiDetailView 结构体体量 297→316、文件 649→701,同条 warning 数字增长非新类别)
- 测试**未执行**(AGENTS.md 2026-11-12 铁律;执行收口用户点名/build.sh 发布门)

## 编译问题与解法(过程记录)

1. **工作区预存一处编译破坏(非本单元引入)**:接手时 WikiDetailView.swift 的日期行已是 `.day(.twoDigits())`(带调用括号),本 SDK 的 `Date.FormatStyle.Symbol.Day.twoDigits` 是静态属性,报「cannot call value of non-function type」;HEAD 版本为属性形态 `.day(.twoDigits)`(基线 lint 亦证 HEAD 可编译)。按 HEAD 形态还原,与本单元改动无关的既有漂移就此消除。
2. swiftformat spaceInsideComments / swiftlint comment_spacing:4 处 `//（`全角括号续行注释补空格(`// （`),重跑双 lint 全绿。

## 眼验点(检查点人工验证清单)

1. 有 duration 的视频条目(网格模式):封面加载成功后右下角出现黑底白字时长胶囊(mm:ss / h:mm:ss,数字等宽);占位/失败(站点图标)封面上无角标、无时长条目无角标(AC5.1.1/5.1.2)。
2. agent 补/清 cover 后(图源变化):角标先消失,新图加载成功后再出现——不悬挂在占位图上(评审 N-02)。
3. 详情 meta 行:「视频 · 日期 · bilibili.com · UP 主名 · 40:12」;缺 author 或缺 duration 时对应段与前置「 · 」一起消失,不留空洞(AC5.2.1)。
4. 列表模式右栏详情与网格浮层详情的 meta 行行为一致(AC5.2.2)。
5. 时长段与 author 段同字号(12pt),仅数字等宽渲染差异(评审 N-01);VoiceOver:角标不发音(装饰性),时长文字在 meta 行可读(NFR5)。

## 留给评审的注意点

- LinkPreviewImage 的 init 显式参数扩展(source/host/onLoaded 默认 nil)是既有签名上的加参,仓库内唯一调用点即 WikiGridCard(已同步),外部无调用者。
- metaSegmentText 的 author/duration 段前景取 inkSecondary(与日期值段同档;type/site 为三级灰),设计文档未钉该色——按「值段」惯例取,评审可裁。
- DurationBadgeView 的显隐 gate 在视图内部(而非卡片 overlay 的 if):两处引用同一纯函数,语义单源;若评审倾向卡片侧 gate 可平移,判据不变。
