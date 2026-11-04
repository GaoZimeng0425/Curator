# NFR 设计问题 — u4-gallery-ui

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [性能] 设计图缩略图的加载机制（NFR3.2 渐进加载）？

背景：设计图卡片需要缩略图渐进加载且不阻塞滚动。C3 只读面（增补请求）提供 resolve/thumbnail 路径定位；加载与缓存机制未定。

A. Kingfisher 本地文件加载——C3 resolve 拿路径，KFImage(fileURL) 走 Kingfisher 现成缓存/渐进/降采样（项目已有依赖，远程头像同库不新增）
B. NSImage 同步加载——直接 Image(nsImage:)，简单但无缓存无降采样（千条滚动有内存风险）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **设计图缩略图用 Kingfisher 本地文件加载**：C3 resolve 只读面拿路径，KFImage(fileURL) 走现成缓存/渐进/降采样（零新增依赖；远程头像同库）。
- 顺带吸收 nfr-requirements 三条留开项：豁免措辞收窄（本文件安全设计按 NFR7 原文）、超时数字锚定 C2 契约口径（不引具体数字）、NFR5.x/6.x 子号在本阶段派生。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
