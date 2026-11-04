# 契约设计问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [架构] Swift 侧跨单元接口形态？（单元生成评审 R-01 的接缝落地）

背景：u4（画廊 UI）要调收录编排、u2（编排）要调图片落盘，但单元 DAG 上没有这些边（为保并行）。

A. 端口协议——u2/u4 声明所需 Swift protocol（如 CaptureSubmitting / ImageStoring），实现方注入，配合 mock 先行并行开发（架构师推荐：与既有纯函数/注入惯例一致）
B. 补边——直接在 DAG 上加 u4→u2、u2→u3 边（拓扑变化，并行度降低）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：端口协议注入——u2/u4 声明所需 Swift protocol，实现方注入，mock 先行并行开发）

## Q2. [架构] HTTP 收录协议里图片怎么传？

背景：扩展抓的页面图片要经 POST /capture 送进主应用。

A. base64 内嵌 JSON（简单，wxt fetch 友好；单图通常 < 2MB 可接受）
B. multipart/form-data（二进制友好但 wxt 侧构造繁琐）
C. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-27，Guide me 模式：multipart/form-data——HTTP 收录协议图片用 multipart 传递）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
