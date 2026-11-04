# 功能设计问题 — u3-capture-channels

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [通道] ShareExtension 的失败态处理（AC5.1.2 同语义「不排队不静默丢」）？

背景：分享扩展是独立进程，主应用未运行时扩展无法提交。ADR/unit-of-work 已定「扩展失败态不排队」。

A. 即时失败提示——主应用未运行/通道不可达时，扩展 UI 直接显示失败原因（如「Curator 未运行」）+「打开 Curator」按钮（拉起主应用后用户手动重发）；不排队不缓存
B. 拉起并等待——扩展拉起主应用并短暂轮询通道（如 3s），可达即自动重发；超时才显示失败
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [图片] ImageStore 缩略图生成时机（NFR3 渐进加载）？

背景：C3 契约有 thumbnail 端点；缩略图生成时机影响首次浏览性能与存储。

A. 收录时同步生成——store() 落盘原图后立即生成缩略图（一次性成本，浏览零等待）；失败则 thumbnail 端点回落原图
B. 首次访问时生成并缓存——浏览时按需生成（收录零额外成本，首张卡片略慢）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **ShareExtension 即时失败提示**：主应用未运行/通道不可达时，扩展 UI 直接显示失败原因 +「打开 Curator」按钮（拉起主应用，用户手动重发）；不排队不缓存。
- **缩略图收录时同步生成**：store() 原子落盘后立即生成缩略图（浏览零等待）；生成失败则 thumbnail 端点回落原图（渐进不阻断）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
