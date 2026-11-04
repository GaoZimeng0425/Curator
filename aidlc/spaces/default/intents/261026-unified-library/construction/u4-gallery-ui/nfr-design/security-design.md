# 安全设计 — u4-gallery-ui

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。吸收 nfr-requirements R-01：豁免措辞按 NFR7 原文收窄。

## 网络边界（NFR7.5 定稿）

- **U4 自有代码零网络 import**：全部取数经端口（C1 查询 / C2 submit·refetch / C3 只读增补面）。
- **豁免面严格按 NFR7 原文**：仅「既有头像拉取」（Kingfisher 既有 GitHub 头像点）+ 收录元数据抓取（U2）。**图标（favicon 等）不做任何网络拉取**——图标素材只经收录 payload/元数据字段由 U2 落入库内随条目呈现；若库内无图标则呈现类型角标（TypeBadge 兜底，不发起网络）。
- 缩略图加载（本阶段 Q1=A）为**本地文件** Kingfisher 加载（fileURL），非网络面。

## 呈现安全（NFR7.6）

- 文章正文/标题/笔记以 SwiftUI Text/TextEditor 渲染：无 HTML 求值、无远程资源加载、无脚本面；超长截断省略（AC2.5.3）。
- 拖拽输入白名单：仅 URL 与图片 UTI 两类，其余静默忽略；载荷全部交 C2 submit（U2 侧不可信输入防线）。
- 「在访达中显示库目录」经 C3 libraryLocation 只读定位（NSWorkspace reveal），U4 不做路径拼接。

## 子号派生（吸收 nfr-requirements R-03）

- NFR5.1 呈现层降级面：三态/缺图占位/截断——任何取数失败不白屏（本文件与 performance-design 错误降级节共同承载）。
- NFR6.1 双层可访问性验收：XCUITest accessibility audit（自动）+ VoiceOver 走查清单（验收门勾选）——详细验收面见 tech-stack T4 与组件可访问性节。
