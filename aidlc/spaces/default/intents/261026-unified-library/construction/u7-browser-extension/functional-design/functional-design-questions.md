# 功能设计问题 — u7-browser-extension

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)（U7：wxt MV3 Chrome/Edge popup 极简+文章正文抓取+CaptureServer 提交协议+token 注入配置流；独立 npm 构建 `extension/` 目录）、[故事 stories](../../../inception/user-stories/stories.md) US5.1/US5.2（AC5.1.1/5.1.2/5.2.1/5.2.2）、[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR3.1/FR3.2/FR1.5）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C4：multipart+X-Curator-Token，**开放问题「配对流程：手动粘贴 vs 深链」明确留本阶段定**；C2 增补 body/title/favicon——u3 解析器已按 BR3.10 暂存，owner=u2 建议本单元前落地）、DESIGN.md v5 ExtensionPopup（320×140：标题+favicon+类型+Capture；成功 ✓ 自动关；失败显示未运行态）。

## Q1. 扩展配对流程（C4 开放问题，本阶段必答）

主应用 token **每次启动轮换**（NFR7.9），Chrome 扩展读不到 App Group 文件——扩展拿 token 的方式：

- A. **每次重启重新粘贴**：主应用设置页「扩展配对」区一键复制 host:port+token；扩展 options 粘贴一次生效；主应用重启后扩展提示「Curator 已重启，请重新配对」→ 再粘贴（零服务端改动；重启频繁则体验差）
- B. **配对 token 独立生命周期**（推荐）：u3 侧 additive——CaptureServer 增加第二凭据 pairToken（持久随机生成、0600 落盘、用户可「重置配对」），/capture 接受任一 token；主 token 仍每次启动轮换不变。扩展配对一次长期有效。安全成本≈0（ADR-002 本机同用户进程本就可读文件，token 是软边界）；代价=u7 Bolt 内顺带 u3 侧小改+测试，NFR7.9 措辞 additive 补一句
- X. Other (please specify)

[Answer]: B

## Q2. C2 增补 body/title/favicon 的落地路径（AC5.2.1 正文进库的必要条件）

u3 解析器已暂存三字段（BR3.10）；CaptureService（C2）尚未接收。AC5.2.1 要求正文随条目进库：

- A. **u7 Bolt 内顺带落地**（推荐）：u7 code-gen 计划显式一步——CaptureService.submit 接收可选 body/title/favicon 进 ItemDraft（文章类型正文进条目、标题优先扩展侧值、favicon 走既有 ImageStoring）；C2 additive versioning 合规；挂起接缝先例（u4/u5 均请求过）
- B. 暂不落地：AC5.2.1 无法满足（正文收了进不了库）——违背 Must 故事，不可行，仅列此对照
- X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **Q1=B**：配对 token 独立生命周期——CaptureServer 增第二凭据 pairToken（持久、0600、可重置），/capture 接受任一 token；主 token 轮换语义不变（NFR7.9 additive 补一句）；扩展配对一次长期有效
- **Q2=A**：C2 增补 body/title/favicon 在 u7 Bolt 内顺带落地（CaptureService 接收可选三字段进 ItemDraft；u3 解析器已暂存，只差 C2 侧接收）

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
