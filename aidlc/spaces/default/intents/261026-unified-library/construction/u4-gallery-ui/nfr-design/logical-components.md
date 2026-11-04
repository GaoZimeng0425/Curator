# 逻辑组件清单 — u4-gallery-ui

> 输入：[组件 frontend-components](../functional-design/frontend-components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)。为 Infrastructure Design 提供组件视图。

## 组件清单

| 组件 | 职责 | 故障域 | 爆炸半径 |
|---|---|---|---|
| C-1 GalleryModel（@Observable） | 分区/搜索/筛选/排序输入态；结果经 U1 纯函数派生（不持结果） | 进程内 | 输入态错误仅影响当前视图；查询无状态可重算 |
| C-2 SidebarPartitionBar | 五类分区+全部/最近+高频标签组（tagCounts 经 C1） | 视图 | 局部 |
| C-3 Toolbar（SearchField/FilterBar/SortMenu/AddEntryButton） | 搜索聚焦、四维筛选胶囊、排序、「+」入口 | 视图 | 局部 |
| C-4 GalleryGrid + ItemCard/TypeBadge | 惰性卡片网格（LazyVGrid）；千条渲染 | 视图 | 局部（单卡片渲染失败占位） |
| C-5 ThumbnailLoader | 设计图缩略：C3 resolve → KFImage(fileURL) 缓存/渐进/降采样（Q1=A） | 本地文件加载 | 失败→占位符（AC2.5.2），不阻断网格 |
| C-6 DetailOverlay（含 TechComboEditor/MarkBar） | 详情浮层四变体；标注经 C1 mark、组合编辑经 C1 upsert | 浮层 | 局部；编辑失败回显 |
| C-7 CapturePanel（含 TypePicker/TechComboVariant） | ⌘⇧C/「+」/拖拽后的收录面板 UI；经 C2 submit/refetch | 面板 | 局部；错误内联不关面板 |
| C-8 DropDestination | 画廊/Dock 投放白名单（URL/图片 UTI）→ C2 submit | 视图边界 | 局部 |
| C-9 TriStateView | 空/加载/错误三态+缺图占位+访达入口（经 C3 libraryLocation） | 视图 | 呈现层降级面（NFR5.1） |
| C-10 InboxRetirement | 收件箱视图/命令退役执行（ADR-005 清单） | 一次性迁移 | 全局（移除入口）——退役清单逐条记录 |

## 隔离与共享资源

- **零持久化所有权**：一切数据经 C1/C2/C3 端口；视图层无独立存储。
- **网络隔离**：除既有 Kingfisher 头像点（远程）与缩略图本地加载（非网络），零网络面；图标不做网络拉取（TypeBadge 兜底）。
- **U5 挂点**：DesignSection 协议（占位网格实现 ←→ U5 瀑布流实现注入）；LargeImageOverlay 随 U5 启用。
- **测试边界**：Model 派生计时断言（千条合成样本）；组件 audit 用例（XCUITest）；体感项手动清单。

## NFR 方案落点

| ID | 方案 | 落点 |
|---|---|---|
| NFR1.2 | Model 派生单次重算+防抖 50ms+计时断言 | C-1 |
| NFR2.1 | NSPanel+Carbon 热键，同步构建轻面板 | C-7 |
| NFR3.2/3.3 | LazyVGrid+KFImage 缓存降采样/切换派生 <100ms | C-4/C-5/C-1 |
| NFR5.1 | 三态+占位+截断呈现层降级面 | C-9 |
| NFR6.1 | audit+VoiceOver 双层验收 | 全组件（可访问性节） |
| NFR7.5/7.6 | 零网络 import（头像点除外）、呈现零求值 | 全组件 |
