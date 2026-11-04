# 前端组件 — u4-gallery-ui

> 输入：[功能规格 functional-spec](functional-spec.md)、[DESIGN.md v5](../../../../../../DESIGN.md)、[精稿映射 design-system-mapping](../../../inception/refined-mockups/design-system-mapping.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。视图状态收敛 @Observable 模型；数据经 C1 端口、收录经 C2。

## 组件层级

```text
AppScene
├─ SidebarPartitionBar（五类分区+全部/最近+高频标签组 top12；类型图标+选中态）
├─ Toolbar
│  ├─ SearchField（⌘F 聚焦；即时查询）
│  ├─ FilterBar（筛选弹出+活动筛选胶囊+一键清除）
│  ├─ SortMenu（时间/标题）
│  └─ AddEntryButton（「+」：唤起与 ⌘⇧C 相同的收录面板，AC1.5.2）
├─ GalleryGrid（自适应卡片网格 250-330pt；分区视图与搜索结果共用）
│  └─ ItemCard（首字母方片+TypeBadge+标题/副行+状态圆点+收藏星）
│     └─ TypeBadge（14pt 圆角角标：类型色 14% 底+描边+SF Symbol）
├─ DesignSectionPlaceholder（Q2=A：网格占位；U5 挂点协议预留 → DesignMasonryGrid）
├─ DetailOverlay（≤660×680 浮层骨架；产品/文章含正文/视频/技术栈四变体）
│  ├─ TechComboEditor（胶囊清单：增删排序；类型色胶囊）
│  └─ MarkBar（状态/收藏/笔记；⌘1-4 详情聚焦设状态）
├─ CapturePanel（⌘⇧C 全局唤起；480 宽毛玻璃）
│  ├─ TypePicker（识别预填可改下拉）
│  ├─ NoteTagsEditor（可选 note/tags）
│  ├─ TechComboVariant（技术栈展开：胶囊区+用途字段）
│  └─ ResultBanner（existing 跳转提示 / degradedMetadata 降级 toast+补抓）
├─ LargeImageOverlay（设计图大图：←→ 切换、Esc/遮罩关——随 U5 瀑布流启用）
├─ DropDestination（画廊区域/Dock 投放 → C2 submit）
└─ TriStateView（空态 CTA/加载/错误；图片缺失占位+访达入口）
```

## 状态设计

- `GalleryModel`（@Observable，主场景）：当前分区、搜索词、FilterBar 四维筛选、排序键 → 经 U1 纯函数查询派生结果（模型不持查询结果，store 不持查询结果的既有惯例）；200ms 响应目标依赖 U1 预计算。
- `CapturePanelModel`（@Observable）：输入文本、识别类型（可改）、note/tags/comboItems/purpose、提交中/结果态（created/existing/degradedMetadata）；submit 异步挂起期显示进行中（C2 上界内）。
- `DetailModel`：当前条目、标记编辑（经 C1 mark/update）；TechComboEditor 增删即时保存。

## 交互流与校验

- 搜索：输入即查（防抖≤50ms）；空串=清除搜索。
- FilterBar：四维组合交集；无结果空态含「清除全部筛选」。
- CapturePanel 校验：空输入禁用 Enter；imageData 缺失时提示；submit 错误内联呈现不关面板。
- 拖拽：onDrop 判定 URL/Data 图片 → 组 CapturePayload → submit；失败报错零半成品。

## API 集成点

- C1：snapshot/find（查询源，含 tagCounts/topTags 纯函数——高频标签组）、mark（状态/收藏/笔记，UserMarkChange）、upsert（TECH COMBO 组合/用途等内容显式更新，BR1.4 语义）。
- C2：submit（面板/拖拽/「+」入口）、refetch（补抓入口——C2 additive 增补请求见功能规格「契约接缝与增补请求」）。
- C3（只读，增补请求见功能规格）：resolve/thumbnail/libraryLocation——设计图缩略、缺图占位与「在访达中显示库目录」；禁止假设 u3 目录布局。
- U5 挂点：`DesignSection` 协议（网格占位实现 vs 瀑布流实现注入）。

## 可访问性基线（NFR6）

全键盘可达（⌘F/⌘⇧C/⌘1-4/Esc/←→）；VoiceOver：分区/卡片/角标/标记控件可读标签；类型色双值深浅模式正确切换（AC2.6.2）；`accessibilityIdentifier` 语义标签沿用 U1 惯例。
