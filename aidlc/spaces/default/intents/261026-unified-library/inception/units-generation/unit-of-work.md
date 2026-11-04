# Unit of Work — Curator 统一资料库

> 输入：[组件目录](../domain-design/components.md)、[ADR](../domain-design/decisions.md)、[需求](../requirements-analysis/requirements.md)、[用户故事](../user-stories/stories.md)、单元问答 Q1-Q2（7 单元 / U1 含薄 UI）。本工件只描述拓扑；交付次序（经济排序）属交付规划阶段。

## Unit 定义

| Unit ID | Directory | 名称 | kind | 复杂度 | 部署模型 |
|---|---|---|---|---|---|
| U1 | u1-library-core | 五类数据核心（薄切片承载者） | library | L | 嵌入主应用 |
| U2 | u2-capture-core | 收录编排核心 | library | M | 嵌入主应用 |
| U3 | u3-capture-channels | 收录通道（HTTP+分享） | library | M | 嵌入主应用 + Share Extension target |
| U4 | u4-gallery-ui | v5 画廊 UI | ui | L | 嵌入主应用 |
| U5 | u5-design-gallery | 设计图瀑布流 UI | ui | M | 嵌入主应用 |
| U6 | u6-migration | 迁移与退役 | library | M | 嵌入主应用（首启触发） |
| U7 | u7-browser-extension | Chromium 扩展（wxt） | ui | M | 独立构建（浏览器加载） |

### U1 u1-library-core（薄切片承载者）

- **边界与职责**：LibraryItem/UserMark 领域模型与单一 SwiftData 容器（ItemStore/UserStateStore）；canonicalKey 判重与归并语义沿用（ADR-004）；LibraryQuery 五类分区/搜索/筛选/排序纯函数；searchText 快照预计算；**最小五类画廊薄 UI**（临时简易网格，能展示五类、点击看摘要、可搜索——只为端到端验证 收→存→显→搜，U4 替换为完整 v5 界面）。
- **实现约束**：TDD；测试零磁盘副作用（inMemory 容器）；既有 URLNormalizer 契约用例保持绿；薄 UI 用最简 SwiftUI，不做设计还原。
- **薄切片说明**：本单元在 DAG 首位；可在无任何后续单元时独立运行（内置调试收录入口写入五类各一条样例即可演示）。

### U2 u2-capture-core

- **边界与职责**：CaptureService（类型识别规则/判重/编排落库）+ MetadataFetcher（URLSession 抓标题/站点名，失败降级裸链接，补抓入口）。不含图片落盘（U3 之后由 ImageStore 承接——见依赖注）。
- **实现约束**：网络仅 GET；NFR7 白名单；判重复用 U1 canonicalKey。

### U3 u3-capture-channels

- **边界与职责**：ImageStore（图片复制入库目录/原子写/缩略图，归属收录链路的文件边界）+ CaptureServer（127.0.0.1 随机端口 + token 鉴权，POST /capture）+ ShareExtension target（分享载荷转换与提交，未运行时拉起主应用）。
- **实现约束**：token 启动期生成；扩展失败态不排队；图片原子写（NFR4）。

### U4 u4-gallery-ui

- **边界与职责**：完整 v5 画廊——五类分区侧栏、卡片网格与 TypeBadge、详情浮层（产品/技术栈 TECH COMBO/文章含正文/视频）、通用状态/收藏/笔记、空/加载/错误三态、FilterBar 与排序、收录面板 UI 侧（含技术栈展开变体）与拖拽投放；**移除收件箱模式**（视图/命令/契约用例退役清单）。
- **实现约束**：DESIGN.md v5；平台基线可访问性；⌘1-4 语义改为详情聚焦时设状态。

### U5 u5-design-gallery

- **边界与职责**：DesignMasonryGrid 瀑布流（列宽自适应/渐进加载/虚拟化）、DesignImageCard、LargeImageOverlay（←→ 切换）、多选与批量打标签操作条。
- **实现约束**：NFR3 60fps；缺图占位不阻断（FR7.1）。

### U6 u6-migration

- **边界与职责**：MigrationRunner——旧报告 md（经既有 DailyReportParser 退役封装）+ 旧 SwiftData 状态 → 新库写入；幂等重试；数量/状态分布校验与差异清单；迁移首启卡数据与触发（组合根挂接，Presentation 呈现）；**报告通道退役**（DirectoryWatcher 挂载与设置项移除）；原始 md 永不写删。
- **实现约束**：AC4.1.4 归并结果不变；FR6.2 可重试。

### U7 u7-browser-extension

- **边界与职责**：wxt（Manifest V3，Chrome/Edge）popup（极简：识别类型+一键 Capture）；文章正文抓取（复用 memory-prosthetic 方案）；与 CaptureServer 的提交协议（token 注入配置流）；不可达失败态与重试。
- **实现约束**：独立 npm 构建，随主应用仓库存放（目录 `extension/`）；协议与 U3 共同演进。

## 跨单元横切关注

- canonicalKey 语义（U1 定义，U2/U3/U6 消费）
- 类型识别规则（U2 定义，U7 popup 展示复用）
- token/端口生命周期（U3 定义，U7 消费）
- 收件箱契约用例退役清单（U4 执行，记录于其 Functional Design；对应需求评审 R-01 处置）
