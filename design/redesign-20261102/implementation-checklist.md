# Curator 落地改动清单(2026-11-02)

> 对应 `findings.md` 的问题编号;原型对照 `direction-a/index.html`(保守)与 `direction-b/index.html`(大胆)。
> 每条标注:**[纯视觉]** 只动布局/样式代码,不改数据流与交互语义;**[行为]** 改变交互语义或需要动 Model/Store。
> 排序即建议实施顺序:P0 → P1 → P2。P0 全部可以在**不改架构**的前提下落地(方向 A 口径)。

## P0 — 修主工作流断链与数据丢失(先做,1-2 天量级)

| # | 问题 | 改动 | 文件 | 类型 |
|---|---|---|---|---|
| 1 | U1 详情打不开原始链接 | 详情头部下加动作行:「打开链接」(NSWorkspace.open + 失败 toast)、「拷贝链接」;链接文本可点 | `Curator/Views/Gallery/DetailOverlayView.swift`(standardMeta/videoCard 区) | [行为] |
| 2 | U1/U21 网格无打开路径 | 卡片右键菜单加「打开链接 / 拷贝链接 / 拷贝标题」;卡片加 `onTapGesture(count:2)` 双击打开 URL(单击仍开详情) | `Curator/Views/Gallery/GalleryGrid.swift`(MarkContextMenu + ItemCard) | [行为] |
| 3 | U2 Esc 关闭丢笔记 | ① `detailPresented` 的 set(false) 分支先 `detailModel.commitNote(noteDraft)`(笔记草稿提到 model 或用 onDisappear 提交);② 删除 TextEditor 上无效的 `.onSubmit`,改 ⌘↩ 快捷键 + 失焦自动提交 + 显式「保存」按钮保留 | `Curator/Views/Gallery/GallerySceneView.swift:94-103`、`DetailOverlayView.swift:193-221`、`DetailOverlayModel.swift` | [行为] |
| 4 | U3 全局热键唤不起面板 | 热键回调里 `NSApp.activate(ignoringOtherApps: true)` + 主窗口 `makeKeyAndOrderFront`,再 `panel.begin()`;主窗口关闭时先 `openWindow(id:"main")` | `Curator/Hotkey/GlobalHotkeyCenter.swift` 回调侧(或 `CuratorApp.swift:47` 闭包内) | [行为] |
| 5 | U10 收录面板不聚焦 | CapturePanelView 加 `@FocusState`,onAppear 聚焦输入框;`begin()` 后读 `NSPasteboard`,含 http(s) URL 则预填并显示「从剪贴板带入」chip(可一键清除) | `Curator/Views/Capture/CapturePanelView.swift`、`CapturePanelModel.swift`(加 clipboard 预填) | [行为] |
| 6 | U5 空分区死胡同 | `hasActiveNarrowing` 语义拆分:partition 为类型分区时不算「筛选收窄」;空态文案按分区给「收录第一条{类型}」CTA + ⌘⇧C 提示;「清除全部筛选」按钮仅在真筛选(search/filter)活动时出现 | `Curator/Views/Gallery/GalleryModel.swift:122-126`、`TriStateView.swift:52-81` | [行为] |
| 7 | V2 角标不可读 | TypeBadge 字号 9→11pt(图标 8→10pt semibold)、胶囊 11pt 下限全库执行(侧栏计数 10→11pt) | `TypeBadge.swift`、`SidebarPartitionBar.swift:76-79`、`GalleryGrid.swift:129-132` | [纯视觉] |

## P1 — 结构性 UX 修复(方向 A 主体,2-4 天量级)

| # | 问题 | 改动 | 文件 | 类型 |
|---|---|---|---|---|
| 8 | V1 双重 chrome | 搜索/筛选/排序/收录收进 unified titlebar:`.toolbar` + `.searchable`(或自定义 ToolbarItem),删除内容区工具栏行;标题栏高度内回收 ~46pt 内容空间 | `GallerySceneView.swift:24-28`、`GalleryToolbar.swift`(整文件重排为 ToolbarItem 形态) | [纯视觉]*(布局重构,不改数据流) |
| 9 | U13 筛选不外显 | 内容区顶部加 36pt 上下文条:分区标题 + 结果计数 + **活动筛选胶囊(每个可单独 ✕ 撤销)**;排序菜单标签显示当前口径 | `GalleryToolbar.swift` → 新 `GalleryContextBar.swift`(或并入 GallerySceneView) | [行为](轻) |
| 10 | U4 标签死后不可维护 | 详情加「标签」节:胶囊可删 + 添加输入框 + 基于 `GalleryModel.topTags` 的建议 chips;写入走 `store.update(ItemChange(tags:))` | `DetailOverlayView.swift`(新 tagSection)、`DetailOverlayModel.swift`(addTag/removeTag) | [行为] |
| 11 | U7 详情阻断连续整理 | 详情浮层底部加「← 上一条 / n / 总数 / 下一条 →」(序列=当前 results,复用 OverlaySequence);← → 键切换 | `DetailOverlayView.swift`、`GalleryModel.swift`(暴露有序 results 索引) | [行为] |
| 12 | U6 设计图进不了详情 | 大图浮层(LargeImageOverlay)右下角加「详情 ⓘ」入口 → 打开 DetailOverlayView(designImage 变体);瀑布流右键菜单加「查看详情」 | `DesignGallery/LargeImageOverlay.swift`、`DesignImageCard.swift`(taggingEntry 旁) | [行为] |
| 13 | U9 无选中态/键盘 | ItemCard 加选中态(琥珀 2pt 描边,DESIGN.md 的 1.5 在深色下偏弱);GalleryGrid 外层包 ScrollViewReader + `onMove` 式键盘导航(↑↓←→ 移动选中、↩ 开详情、空格快看);卡片 `.focusable()` | `GalleryGrid.swift`(ItemCard + 网格容器) | [行为] |
| 14 | U8 无删除 | 详情「⋯」菜单 + 右键菜单加「从资料库移除…」(确认弹层;设计图连带图片文件交由 ImageStore 清理口径) | `DetailOverlayView.swift`、`GalleryGrid.swift`(MarkContextMenu)、新增 store 删除接缝 | [行为] |
| 15 | U18 收录成功无去向 | 提交成功后:若新条目不在当前分区,toast「已收录到 {类型}分区 · 查看」;若在,滚动定位并短暂高亮(琥珀描边脉冲 1.5s) | `CapturePanelView.swift:32-40`、`GalleryModel.swift`(reveal(key)) | [行为] |
| 16 | U15 菜单栏空 + 调试菜单 | 「调试」菜单包 `#if DEBUG`;补 File 菜单「快速收录 ⌘⇧C」、View 菜单(六个分区 ⌘1-6? 至少列出)、Find 菜单承载 ⌘F(替代零尺寸隐形按钮) | `CuratorApp.swift:108-128` | [行为](轻) |
| 17 | U16 窗口最小尺寸 | minWidth 1080→900,minHeight 660→600;GallerySceneView detail minWidth 720 删除 | `CuratorApp.swift:91`、`GallerySceneView.swift:30` | [纯视觉] |
| 18 | U12 类型双路径 | 保守解:进入类型分区时,筛选菜单的「类型」Picker 自动同步且禁用(标注「由侧栏分区决定」) | `GalleryToolbar.swift:99-104` | [行为](轻) |

## P2 — 视觉统调(1-2 天量级,可穿插进行)

| # | 问题 | 改动 | 文件 | 类型 |
|---|---|---|---|---|
| 19 | V4 卡片底不齐/层次弱 | tagRow 改为常驻槽位(minHeight 20,无标签时渲染占位保持网格节奏);卡片底 `background.secondary` → `background`(深色下与窗口底拉开),hover 描边保留 | `GalleryGrid.swift:158-178,96` | [纯视觉] |
| 20 | V3 元数据对比度 | 日期/计数 `.tertiary` → 自定 4.5:1 达标灰(tokens `--label-tertiary`);副行 `.secondary` 保持;节标签 11pt semibold + 0.06em 字距 | `GalleryGrid.swift`、`SidebarPartitionBar.swift`、`DetailOverlayView.swift:223-229` | [纯视觉] |
| 21 | V5 sheet 内双装饰 | DetailOverlayView 去掉内层 `.background(RoundedRectangle(16)) + .padding(24)`,直接用系统 sheet 圆角;CapturePanel 的 `ultraThinMaterial` 改 `background`(sheet 下材质无效) | `DetailOverlayView.swift:23-26`、`CapturePanelView.swift:29-30` | [纯视觉] |
| 22 | V6 空面板误展开 TECH COMBO | `refreshInferredType` 对空输入不预填(保持默认「文章」或「待识别」),combo 区仅在用户显式选技术栈时展开 | `CapturePanelModel.swift:236-246`、`CaptureTypeInference.swift:30-31` | [行为](轻) |
| 23 | V7 文案/符号 | 「TECH COMBO」→「技术组合」;按钮去掉「(Esc)/(↩)」后缀(快捷键进菜单/tooltip);「收录」图标 arrow.down.circle → plus 或 tray.and.arrow.down | `DetailOverlayView.swift:371`、`CapturePanelView.swift:80,95` | [纯视觉] |
| 24 | U22 撞图标 | 「全部」分区 symbol `square.grid.2x2` → `square.grid.3x3`(或 `tray.full`),与「产品」区分 | `Curator/Query/UnifiedQuery.swift:36`(或 partition symbol 所在处) | [纯视觉] |
| 25 | V9 侧栏全饱和五色 | 侧栏类型图标用类型色 72% 透明度变体(tokens `--type-*-muted`),遵守「类型色仅三处」纪律 | `SidebarPartitionBar.swift:53-54`、`Theme/Design.swift`(加 typeColorMuted) | [纯视觉] |
| 26 | V10 状态分段 | 分段控件改四段(想试/已装/在用/放弃,选中段带状态色圆点),「未定」改独立 × 清除按钮 | `DetailOverlayView.swift:285-293`(MarkBar) | [纯视觉]+轻行为 |
| 27 | V8 详情排版 | LabeledContent「链接」改单行链接条(icon+域名+↩ 打开);正文左对齐;星标与分段控件基线对齐;note 编辑器 min 88→76 + 显式保存态标签 | `DetailOverlayView.swift` 各 section | [纯视觉] |
| 28 | V11 空态图标 | `photo.on.rectangle.angled` → `tray`(全部)/按分区换图标;文案按分区分型(与 #6 同一处落地) | `TriStateView.swift:54` | [纯视觉] |
| 29 | U19/U24 顺带 | 空态图标文案分型一并落地(#6);MigrationFirstRunCard 若排期,消费 `migrationCardState` 显示首启卡 | `CuratorApp.swift:29`(排期项) | [行为] |

## 方向 B 独有改动(若选 B,在 P0 完成后追加)

| # | 改动 | 涉及 | 类型 |
|---|---|---|---|
| B1 | 类型分区从侧栏移到画廊顶部范围芯片(带计数);侧栏换「待处理队列(想试/未读/元数据缺失)」 | `SidebarPartitionBar.swift` 重写、`GalleryModel.swift`(partition 语义拆成 scope+bucket) | [行为] |
| B2 | 详情改右侧检查器(HSplitView 第三栏,非模态),⌘I 切换;↑↓←→ 全键盘 | `GallerySceneView.swift`、`DetailOverlayView.swift` → InspectorView | [行为] |
| B3 | 首屏「今日收录」横轨(capturedAt 当日条目) | 新组件 + `GalleryModel` | [行为] |
| B4 | 收录面板改 NSPanel 浮窗(non-activating),支持「收录并继续 ⌥↩」 | `CapturePanelView.swift` 上移到 Window 场景 | [行为] |
| B5 | 设计图大图浮层加元数据侧栏(就地打标) | `LargeImageOverlay.swift` | [行为] |
| B6 | 卡片媒体化:favicon/海报位 + 3pt 类型色侧轨 | `GalleryGrid.swift`(ItemCard) | [纯视觉]+数据 |

## tokens → Swift 落地映射(`Curator/Theme/Design.swift`)

- **色板不变**:类型五色/琥珀/状态四色/来源三色的双值 hex 原样保留(已过精稿,findings 未否色相)。
- 新增两个工具色:`labelTertiaryAccessible`(浅 `rgba(0,0,0,.38)` → NSColor 0x9A9A9E 附近、深 `rgba(255,255,255,.42)` → 0x6C6C70 附近,以 4.5:1 实测校准)与 `typeColorMuted(_:)`(类型色 72-78% 透明度,侧栏图标专用)。
- 字号下限 11pt:`TypeBadge`(9→11)、侧栏计数(10→11)、卡片日期保持 11 但换 tertiary 新色。
- 间距/圆角沿用现有(4 基网格、卡片 12→10 可选);无 token 文件需要新建——`Design.swift` 即单一事实。

## 验证口径建议

- 每条 [行为] 项保持现有 `GalleryViewBehaviorTests` 风格:把决策收成纯函数再钉测试(项目惯例)。
- #3(笔记防丢)建议补一条 UI 冒烟:打开详情→输入→Esc→重开,断言笔记还在。
- #6(空分区)用 `--curator-gallery-audit` 空库启动参数直接目检六种分区空态。
