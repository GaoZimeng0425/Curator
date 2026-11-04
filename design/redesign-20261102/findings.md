# Curator UI/UX 全面走查 Findings(2026-11-02)

## 0. 走查方法与证据基线

- 通读 `DESIGN.md`(v5)、`Curator/Theme/Design.swift`、`Curator/Views/` 全部 22 个视图文件(4006 行)、`CuratorApp.swift`、`GlobalHotkeyCenter.swift`、`CaptureTypeInference.swift`、`UnifiedQuery.swift`、`LibraryItem.swift`。
- 运行取证:`open -a Curator` + `screencapture -l <windowID>`,浅色/深色各一组,利用应用自带的 `--curator-open-detail` / `--curator-open-capture` 启动参数取交互态。截图(`design/redesign-20261102/screenshots/`):
  - `01-main-all-dark.png` / `04-main-all-light.png` — 主画廊·全部分区(实际库已有真实数据)
  - `02-main-detail-dark.png` / `05-detail-light.png` — 详情 sheet 打开态(508×417pt 实测)
  - `03-capture-panel-dark.png` / `06-capture-light.png` — 快速收录面板(480×331pt 实测)
- 环境事实:macOS 26(Tahoe)、系统当前深色;窗口默认 1280×712pt 外接 5K 屏。macOS 26 的 sheet 呈现为**居中浮动卡**(脱离标题栏),这对下述 V5 有直接影响。
- 严重度:S0 = 阻断核心工作流;S1 = 明显降低效率/可学性;S2 = 打磨项。

> 「不好用」最可能的复合成因(按命中日常动作的频率排序):U1 打不开链接 → U10 收录面板不聚焦 → U4 标签死后无法维护 → U7 详情是阻断式 sheet 打断连续整理 → U3 全局热键唤不起面板 → U9 全键盘不可用。这些全部是交互结构问题,不是配色问题——先修可用性,再做视觉统调。

---

## 1. 可用性问题(按严重度)

### S0 — 阻断核心工作流

**U1|详情页打不开原始链接(产品/文章),网格也没有双击打开**
证据:`Curator/Views/Gallery/DetailOverlayView.swift:102-114` — URL 以等宽纯文本呈现,无打开动作;仅视频变体有 `Link`(`:138`)。`GalleryGrid.swift:24-27` 卡片只有单击开详情,无双击;右键菜单(`GalleryGrid.swift:46-67`)只有状态+收藏。全仓库 Views 无 `NSWorkspace.shared.open`(grep 证据)。DESIGN.md「双击行打开主链接」「单一『打开』菜单」均未落地。
影响:资料库的第一任务「找到 → 打开」不成立,用户必须肉眼抄 URL。

**U2|Esc 关闭详情会丢掉未保存的笔记**
证据:`DetailOverlayView.swift:29-31` onAppear 载入 `noteDraft`;保存只有两条路——显式点「保存笔记」小按钮(`:207-217`)或点 ✕(`:231-238` 会 commit)。而 sheet 的系统关闭路径(Esc/遮罩)走 `GallerySceneView.swift:94-103` → `detailModel.close()`,`DetailOverlayModel.swift:30-32` 的 close 不提交笔记。另外 `:203` 给 `TextEditor` 挂 `.onSubmit`——TextEditor(多行)不会触发 onSubmit,「回车保存」心智完全落空。
影响:写了两段笔记按 Esc = 全丢;数据丢失类缺陷,信任杀手。

**U3|全局 ⌘⇧C 不会把 Curator 带到前台**
证据:`GlobalHotkeyCenter.swift` 全文无 `NSApp.activate` / `NSRunningApplication.activate`(grep 证据);热键回调只调 `panel.begin()`(`CuratorApp.swift:47`)。面板是挂在主窗口上的 `.sheet`(`GallerySceneView.swift:41-45`)。Curator 在后台时,用户在 Safari 里按 ⌘⇧C,sheet 出现在**被盖住的窗口**里,看似「没反应」。
影响:「全局快速收录」这一卖点在最常见的场景(正在浏览网页看到想收的东西)下失效。

**U4|标签收录后无法增删改(设计图分区除外)**
证据:`DetailOverlayView.swift` 全文无 tag 编辑;`MarkBar`(`:278-319`)只有状态+收藏;右键菜单 `GalleryGrid.swift:46-67` 同样。标签唯一写入口是收录面板的裸文本框(`CapturePanelView.swift:265-268`,逗号分隔、无自动补全);批量打标只存在于设计图分区(`DesignSelectionBar.swift`)。侧栏 topTags 已是 210/141/137… 的真实长尾(截图 01/04),无补全+无维护入口必然标签碎片化。
影响:检索体系(侧栏标签区是三大导航之一)会随使用逐渐失真,且用户无法补救。

**U5|空分区是死胡同:「清除全部筛选」点了还空**
证据:`GalleryModel.swift:122-126` 把 `partition != .all` 计入 `hasActiveNarrowing`;空类型分区(如还没收录过视频)走 `TriStateView.swift:57-64`「没有匹配的条目 / 清除全部筛选」,而 `clearAllFilters()`(`GalleryModel.swift:154-158`)**不重置 partition**——点完依旧空、按钮也不消失。空分区应给「收录第一条视频」类 CTA。
影响:新用户每个类型分区第一次进入都撞死胡同;也是「不好用」的直接来源之一。

**U6|设计图分区进不了详情:状态/收藏/笔记全部不可达**
证据:`DesignImageCard.swift:162-168` 单击直开 `LargeImageOverlay`(只有图+标题+←→,`LargeImageOverlay.swift:45-67`);右键只有「为选中项打标签」(`:171-178`);`DetailOverlayView` 只能从普通网格进入(`GalleryGrid.swift:24-27`)。
影响:五类里体量最大的一类(设计图)享受不到打标体系;要给设计图设状态得绕道「全部」分区。

**U7|详情是阻断式 modal sheet,无法连续整理**
证据:`GallerySceneView.swift:35-40` sheet 呈现;无上一条/下一条(大图浮层有 ←→,常规详情没有);⌘1-4 设状态仅在 sheet 聚焦时生效(`DetailOverlayView.swift:256-272` 的零尺寸按钮)。连续打标 10 条 = 开-设-关-找下一条 ×10。
影响:与「个人资料库·日常整理」的核心节奏冲突;对照 DESIGNG.md 的「浮层」语义(应浮于画廊之上、可边看边标)。

**U8|没有任何删除/移除条目的入口**
证据:grep `role: .destructive` 仅配对重置(`ExtensionPairingSection.swift:79,94`);Views/Models 无 delete 路径。收录错了(误拖图片、判重漏网)的条目永久留在库里。
影响:库只会越来越脏,且无自助手段。

**U9|网格无选中态、无键盘导航,多选仅设计图分区有**
证据:`GalleryGrid.swift:24` 单击 onTapGesture;DESIGN.md 的「选中琥珀描边 1.5」未实现(仅 hover 描边,`:97-104`);卡片不可 focus(设计图卡片有 `.focusable`+空格,`DesignImageCard.swift:48-52`,普通卡片无);⌘点选多选只在设计图分区(`:163-167`)。
影响:键盘用户(功率用户)在主分区寸步难行;与 macOS 网格惯例(单击选中/回车或双击打开/⌘多选)全面相悖。

### S1 — 明显降低效率/可学性

**U10|快速收录面板不自动聚焦输入框、不预读剪贴板**
证据:`CapturePanelView.swift` 全文无 `@FocusState`;截图 03/06 视觉确认无焦点环。「粘贴 URL → Enter」理想两步,实际是「点输入框 → ⌘V → Enter」三步且需动鼠标。也没有「若剪贴板是 URL 则预填」的快捷路径。
影响:高频入口每次多一次鼠标往返,「快速」名不副实。

**U11|「拖图片到面板」是假承诺**
证据:placeholder `CapturePanelView.swift:62`;面板自身无 `onDrop`(全窗口唯一的 drop 面在 `GallerySceneView.swift:32`,被 modal sheet 盖住);`CapturePanelModel.attachImage`(`:138-144`)没有任何视图调用(grep 证据)。
影响:用户照提示拖图 → 无响应 → 认为功能坏了。

**U12|侧栏「类型分区」与工具栏「类型筛选」双路径冲突**
证据:`SidebarPartitionBar.swift:25-29`(侧栏类型区)vs `GalleryToolbar.swift:99-104`(筛选菜单的类型 Picker)。两者同时在 `UnifiedQuery.items` 生效;partition=技术栈 + filter.type=文章 → 交集为空,无冲突消解、无置灰、无提示。
影响:两套心智(位置 vs 筛选)管同一维度;空结果时用户不知道是哪一层在起作用。

**U13|活动筛选与排序状态不外显**
证据:筛选活动时标签只显示计数「筛选·2」(`GalleryToolbar.swift:124-128`)+ 又来一个「清除筛选(2)」按钮(`:131-140`)——双重表达但**不显示是哪两筛**;排序菜单标签永远是「排序」(`:197-207`),当前口径不可见;搜索后焦点离开无法一眼确认搜索词作用中(除输入框内文字外无结果上下文行,如「"swift" 的 12 条结果」)。

**U14|「画廊」名不副实:卡片视觉主体是 36pt 方片/字母**
证据:`GalleryGrid.swift:139-155` — 有缩略图的条目也只显示 36pt 图;设计图在「全部」分区同样缩到 36pt。真实数据(截图 01/04)显示卡片 90% 面积是文字,3 列 250-330pt 卡片的信息价值密度低,浏览-发现体验更接近列表而非画廊。视频卡片无任何预览帧。
影响:浏览/发现(DESIGN.md 定义的画廊主业)低效——靠读字而非扫图。

**U15|菜单栏近乎空白,调试菜单直达生产**
证据:`CuratorApp.swift:108-128` 唯一 CommandMenu 是「调试」(注入五类样本/注入千条样本);无「收录 ⌘⇧C」菜单项、无 View 菜单(分区切换/排序)、无 Find 菜单(⌘F 由 `GallerySceneView.swift:135-145` 的零尺寸隐形按钮承载)。快捷键对鼠标用户不可发现。

**U16|窗口最小尺寸 1080×660 过大,不适配并排工作**
证据:`CuratorApp.swift:91`(minWidth 1080);detail 区另立 `minWidth: 720`(`GallerySceneView.swift:30`)。13" MacBook 逻辑宽 1440pt,并排浏览器+Curator 不可行;而资料库的典型用法恰恰是「左边看网页右边查库」。

**U17|设置页:实现细节外泄,配对无引导**
证据:`SettingsView.swift:11-15` 把 `~/Documents/Learn/macos` 内部路径写进用户可见文案;配对区(`ExtensionPairingSection.swift:57-89`)给了「一键复制配对串」却没有三步引导(装扩展 → 打开配对页 → 粘贴);热键「设置可改」实为 3 个预设的分段控件(`SettingsView.swift:28-37`),非 key recorder。

**U18|收录成功后无去向反馈**
证据:`CapturePanelView.swift:32-40` 干净创建即 dismiss;`gallery.invalidate()` 只刷新数据,不滚动定位/不高亮新条目;若用户停留在其它分区(在「视频」分区收录了一篇文章),新条目完全不可见,也没有 toast/跳转询问。existing 分支反而有「跳转查看」(`:144-150`)——成功路径的反馈反而弱于重复路径。

### S2 — 打磨项

- **U19|空态文案不分语境**:`TriStateView.swift:52-81` 一套文案+`photo.on.rectangle.angled` 图标打天下;设计图空分区应引导拖图、文章空分区应引导贴链接。
- **U20|键盘覆盖零散**:⌘1-4 仅详情内;网格无 ⌘↑↓ 选下一个、空格预览;Esc 无「清除筛选」语义;无快捷键帮助面。
- **U21|右键菜单缺常规动作**:打开链接/拷贝链接/拷贝标题/在 Finder 显示均无(`GalleryGrid.swift:46-67`)。
- **U22|「全部」与「产品」图标完全相同**:`UnifiedQuery.swift:36` 与 `LibraryItem.swift:28` 同为 `square.grid.2x2`,侧栏两行一模一样(截图 01/04 可见)。
- **U23|详情 tab 未实现**:DESIGN.md「概览/笔记/收录记录」三 tab 实际是单列滚动;已阅/收录历史无处可看(`gallery.open` 写入的 read mark 从未回显给用户)。
- **U24|首启迁移卡从未显示**:`CuratorApp.swift:29` 的 `migrationCardState` 没有任何视图消费(全仓库无 MigrationFirstRunCard 视图),迁移静默发生,用户不知道日报数据已进库。

---

## 2. 视觉问题(按严重度)

**V1|双重 chrome,内容前垂直成本 ~90pt(S1)**
`GallerySceneView.swift:24-28`(标题 + 自定义工具栏行 + Divider)+ `GalleryToolbar.swift:34-50` 自绘 HStack。原生 macOS 应把搜索/筛选/排序/收录收进 unified titlebar(`.toolbar`),为画廊赢回一整行高度。截图 04 视觉测量:标题 ~40pt + 工具栏 ~44-48pt。搜索框为自绘 `.quinary` 圆角矩形(`GalleryToolbar.swift:84-87`),非系统搜索框样式。

**V2|TypeBadge 8-9pt 低于可读底线(S1)**
`TypeBadge.swift:17-20`(icon 8pt / text 9pt / vertical padding 2)。两轮视觉审阅均把徽标文字读错(「双语产品」「极产品」)——事实性不可读。胶囊 11pt 标签、侧栏 10pt 计数(`SidebarPartitionBar.swift:76-79`)同病。

**V3|元数据对比度不足(S1)**
日期 `.tertiary` 11pt(`GalleryGrid.swift:129-132`)、副行 12pt `.secondary`、详情节标签 11pt `.tertiary`(`DetailOverlayView.swift:223-229`)。浅色下截图 04/05 视觉确认「极浅灰,对比不足」。macOS HIG 下限 11pt 且需达 4.5:1;当前多处踩线以下。

**V4|卡片节奏破坏:高度不齐 + 深色下卡片与背景同色(S1)**
副行 `.frame(minHeight: 32)`(`GalleryGrid.swift:89`)但**无标签时整行消失** → 底缘不齐(截图 04 视觉确认「底行不对齐」);卡片底 `.background.secondary` 在深色下与窗口底差异过小(截图 01:卡片几乎无边界感),层次靠 1px hover 描边维持。

**V5|sheet 里再造浮层:双描边、孤岛 ✕、假毛玻璃(S1)**
- `DetailOverlayView.swift:23-26`:系统 sheet(自带圆角窗口)内部再画 16pt 圆角矩形 + 24pt padding → 截图 02/05 中 ✕ 按钮悬在卡片角外,「视觉孤儿」。
- `CapturePanelView.swift:29-30`:`.ultraThinMaterial` 在 sheet 的不透明窗口底上无法产生 DESIGN.md 的「毛玻璃浮层」效果(材质需要透出下层内容;sheet 下方是 dim 遮罩 + 系统窗口底)。规格误实现。
- 详情 sheet 实测塌缩到 508×417pt(内容自适应),远小于 DESIGN.md 的 620×680 理想尺寸,头部拥挤而笔记区大片空白(截图 05 视觉确认)。

**V6|空面板默认展开 TECH COMBO 变体(S2)**
截图 03/06:空输入经 `CaptureTypeInference.swift:30-31`(`.name` → `.techStack`)把面板撑高;「类型自动识别」在零输入时就给了武断预填,首印象噪音。

**V7|文案与符号混用(S2)**
`TECH COMBO` 英文大写节标(`DetailOverlayView.swift:371`、`CapturePanelView.swift:197`)vs 全中文 UI;按钮文案内嵌快捷键「取消 (Esc)」「收录 (↩)」(`CapturePanelView.swift:80,95`)非 macOS 惯例(默认按钮环 + 菜单显示快捷键);「收录」主按钮用 `arrow.down.circle` 图标语义不明。

**V8|详情排版节奏(S2)**
`LabeledContent("链接")` 标签-值基线不齐;一句话正文近乎居中(截图 05);星标与分段控件垂直错位;「状态」Picker 标签可见占地;分段 5 段含「未定」过宽——「未定」语义即清除,应做独立 × 按钮。

**V9|色彩纪律自违反(S2)**
DESIGN.md:「类型五色仅 TypeBadge/组合胶囊/详情 meta 三处」。实际侧栏类型图标直接全饱和类型色(`SidebarPartitionBar.swift:53-54`)成了第四处、且是全 app 彩度最高的区域,与琥珀 tint(`CuratorApp.swift:90`)互相竞争。另:状态分段控件选中段未按规范用状态色(用系统 tint,`DetailOverlayView.swift:285-293`)。

**V10|状态圆点/星标等微元素在深色下发灰(S3)**
`Design.swift:37-43` 状态四色深色值为亮色系,尚可;但 9pt 圆点 + 1.5pt windowBackground 描边在深色卡片上对比弱(截图 01 仅个别卡片可辨)。

**V11|空态图标与「藏品」语义脱节(S3)**
`photo.on.rectangle.angled`(`TriStateView.swift:54`)是照片图库语汇;资料库语境用 `tray`/`archivebox`/`square.grid.2x2` 更贴切。

---

## 3. 与 DESIGN.md v5 的实现差距清单(供提案引用)

| DESIGN.md 要求 | 现状 | 差距证据 |
|---|---|---|
| 卡片「选中琥珀描边 1.5」 | 只有 hover 描边 | `GalleryGrid.swift:97-104` |
| 详情浮层 660×680、投影、圆角 16 | sheet 塌缩 508×417,系统样式 | `DetailOverlayView.swift:23`;截图 02/05 |
| 收录面板「居中 480 宽毛玻璃」 | sheet 内 material 无效 | `CapturePanelView.swift:29-30` |
| 详情 tab(概览/笔记/收录记录) | 单列滚动无 tab | `DetailOverlayView.swift:36-50` |
| 状态色用于分段选中段 | 系统 tint | `DetailOverlayView.swift:285-293` |
| 双击行打开主链接 | 无任何打开路径 | U1 证据 |
| 快速收录「重复 URL 内联提示跳转」 | 已实现 | `CapturePanelView.swift:139-154`(符合) |
| 类型五色三处纪律 | 侧栏图标第四处 | V9 证据 |
| 瀑布流/大图浮层/批量打标 | 已实现且质量尚可 | `DesignGallery/*`(符合) |
