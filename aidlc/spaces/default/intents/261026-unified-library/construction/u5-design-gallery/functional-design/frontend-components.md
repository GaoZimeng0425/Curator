# 前端组件 — u5-design-gallery

> 输入：[功能规格 functional-spec](functional-spec.md)、[DESIGN.md v5](../../../../../../DESIGN.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。视图状态收敛 @Observable 模型（u4 惯例）；数据经 C1 端口、图片只读经 C3（environment `imageReader`）。

## 组件层级

```text
GallerySceneView（designImage 分支替换；u4 挂点=GalleryContentKit 代码注释中的 DesignSection 协议位，u4 组件文档名 DesignSectionPlaceholder，同指一处，本文统一称「u4 挂点」）
├─ DesignMasonryGrid（等宽 220-280pt 不等高；间距 12；原生懒容器列分组滚动）
│  └─ DesignImageCard（缩略图主体+34pt caption：名称截断+标签胶囊≤2；缺图占位；
│     ⌘点选/空格选中态琥珀描边；单击开大图）
│  └─ MasonryLayout（纯函数内核：列数/列宽计算 + 贪心最短列分配 + 比例未知默认 4:3）
├─ DesignSelectionBar（底部操作条：N 计数+标签输入+清除选择+失败内联；空选区隐藏）
├─ LargeImageOverlay（既有浮层骨架：快照序列 ←→、原图渐进、Esc/遮罩关、n/总数指示、缺图占位+访达入口）
└─ TriStateView（空/加载/错误三态，沿用 u4）
```

## 状态设计

- `DesignGalleryModel`（@Observable）：分区条目快照（进入分区时查询结果）、`selection: Set<canonicalKey>`（跨滚动保持，切分区清空）、浮层态（快照序列 + 当前 index）——「store/模型不持查询结果」惯例的例外依据=W3 大图快照裁决（切换防跳变需要稳定序列；快照随分区进入重建，非长期缓存；既有 GalleryModel 的 resultsPhase 同为呈现态先例）。
- 纯函数可测内核（沿 GalleryContentKit 惯例，视图只做排版）：
  - `MasonryLayout.columns(width:target:min:max:)` → 列数/列宽；`assign(items:aspectRatios:)` → 各列条目序列（贪心最短列，一次分列后列归属冻结——比例修正仅调高度，列数/条目集变化才重算）。
  - `BatchTagging.mergedTags(existing:newInput:)` → 并集归一去重（分隔符解析、空白清洗）。
  - `OverlaySequence.neighbors(snapshot:key:)` → 前/后邻居与 n/总数。

## 交互流与校验

- 选中交互：⌘点选/空格切换（焦点项）；普通单击=大图；选区跨滚动保持、切视图清空。
- 打标签输入：回车确认；逗号分隔多个；空白项忽略；全空白禁用确认；执行中操作条锁定显示进度。
- 大图 ←→：键盘与按钮；序列端点禁用对应方向；Esc/遮罩关返回保持滚动位。
- 窗口缩放/列数变化：按首个可见条目锚定恢复滚动（防整屏跳动）。

## API 集成点

- C1：snapshot/find（分区查询）、`upsert`（批量打标签逐项，BR1.4）。
- C3（只读，已落地）：resolve（大图）/ thumbnailFileURL（卡片缩略）/ libraryLocation（访达入口）。
- 无新契约动词（Q1=A）。

## 可访问性基线（NFR6，沿 u4）

全键盘：←→（大图切换）/空格（选中）/Esc（关浮层、清选区）；VoiceOver：卡片可读标签（名称+类型+标签数）、选中态宣告、操作条与计数可读；选中描边非纯色觉传达（描边+勾选角标双通道）；类型色双值深浅正确。
