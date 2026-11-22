# Requirements — 261122-android-viewer

> 来源：用户 2026-11-22 请求与四问裁决（requirements-analysis-questions.md）；架构事实锚定 CodeKB `aidlc/spaces/default/codekb/Curator/`（2026-11-22 全量重扫）。

## Intent Analysis

让 Curator 资料库「出门也能看」：在 Android 手机/pad 上经 Tailscale 私网直连 Mac 上运行的 Curator，随时远程浏览资料。目标是**远程读**，不是复制库——Mac 是唯一数据源与唯一写者，Android 是只读视窗。意图三支点（用户 2026-11-22 裁决）：不需要离线副本、首期只读预览、原生 Kotlin/Compose。

## Functional Requirements

### FR1 只读服务面（macOS 侧新增）
- **FR1.1** 系统应提供独立于现有回环收录面（CaptureServer /health /capture /mcp）的只读 HTTP 服务面，监听 Tailscale 接口（绑定面可在设置中开关），与写通道完全隔离——只读面不暴露任何写端点。
- **FR1.2** 只读面应提供：目录树、条目列表（分页）、条目详情（frontmatter 元数据 + 正文 markdown）、多词加权搜索、封面/预览图字节下发。
- **FR1.3** 列表与搜索应采用移动端分页口径，不受既有 MCP 面截断限制（list_inbox 200 条 / search 100 条）约束。
- **FR1.4** 准入应为扫码对接：App 设置页生成 QR（内含 host + port + 只读 token），Android 端扫码即完成配置；token 可在设置页吊销/再生成（用户原话「有没有鉴权都行」，token 方案为代选落点：零输入成本换回吊销与防误触能力）。
- **FR1.5** 只读数据应取自与 UI/MCP 相同的 `WikiLibrary` 内存投影（同源一致性：agent 归位后 Android 即刻可见）。

### FR2 Android 客户端基础读面
- **FR2.1** 系统应提供目录树导航、条目列表、详情页三段基础读面；详情页以 markdown 渲染正文（语义对齐 Mac 端 cmark 管线）。
- **FR2.2** 详情页应展示元数据（标题/描述/标签/链接/类型/收藏时间等 frontmatter 字段）与状态四段文字（wants/tried/using/abandoned）；**不提供**星标与状态筛选（Q1 E 项裁决：首期不做）。

### FR3 搜索
- **FR3.1** Android 端应提供多词加权搜索，语义与权重对齐 Mac 端 `WikiQuery`（标题 100/标签 60/链接 40/描述 30/正文 10，多词 AND）；搜索在 Mac 端执行。

### FR4 封面与预览图
- **FR4.1** 列表/网格卡片应显示 favicon 与预览图（og:image 等），图片字节经只读面获取。

### FR5 B 站视频内嵌播放
- **FR5.1** B 站视频条目详情页应提供内嵌播放（WebView 播放器，对齐 Mac 端内嵌体验）。

### FR6 原文切换
- **FR6.1** 详情页应提供「正文 | 原文」切换；原文为隔离 WebView 直接加载原 URL（对齐 Mac 端 OriginalPageView 语义，不经只读面代理）。

### FR7 连接管理与降级态
- **FR7.1** Android 端应支持扫码完成连接配置，并可手动编辑/重置连接。
- **FR7.2** Mac 不可达（睡眠/关机/不在网）时应显示明确错误态与重试，不提供任何缓存内容（无离线副本，用户裁决）。

### FR8 pad/phone 自适应
- **FR8.1** 客户端应按 WindowSizeClass 自适应：手机单栏、pad list-detail 双栏；首验与打磨以手机为优先（Q4 裁决），pad 双栏随后兼容验收。

## Non-Functional Requirements

- **NFR1 安全**：只读面仅监听 tailnet 接口，不绑公网/局域网广播地址；token 校验恒定时间比较，失败响应同构 401 防探测；只读面与写通道零共享端点。
- **NFR2 性能**：1100+ 条目规模下列表分页流畅（首屏 ≤ 50 条/页口径由设计定）；搜索/树/详情读取走 Mac 端内存投影，无额外磁盘扫描。
- **NFR3 可用性**：连接状态可见（在线/不可达）；错误信息可读、可操作（重试/改配置）。
- **NFR4 隐私与出网纪律**：macOS 侧不新增出网点（只读面为入站服务）；Android 侧除直连 tailnet host 与 FR6 原文 WebView 直访原站外不出网。

## Constraints

- 现状四阻碍（CodeKB architecture.md Improvement Opportunities）：回环-only 绑定、Host 白名单、token 仅守 /mcp、无 REST 读面——只读面为**并行新增**，不改动现有收录/MCP 面行为。
- 文件树是唯一事实源且只经应用修改（project.md NEVER）：Android 端零写路径。
- 技术栈：Android Kotlin + Jetpack Compose；构建产物为 debug APK（Q3 裁决：仅自用 sideload，不做签名 release/商店发行）。
- 测试纪律（team.md Testing Posture）：契约用例与行为变更同批交付，执行收口 build.sh 发布门或用户点名；macOS 侧新增只读面须在 CuratorTests 落契约用例。
- 每轮 macOS 侧改动后自动 `./build.sh` 到绿（AGENTS.md 口径）。

## Assumptions

- A1 Mac 在需要查看时处于运行且 Tailscale 在线状态；不可达时接受错误态（用户裁决不需要离线，2026-11-22）。
- A2 用户已在或将在两端（macOS 与 Android）安装并登录同一 Tailscale 网络。
- A3 QR 内带 token（见 FR1.4）——用户授权代选。
- A4 手机与 pad 均为用户自有设备，minSdk 取主流近期版本（具体值设计阶段定）。

## Out of Scope

- 离线副本与任何形式的同步引擎（用户裁决 2026-11-22）。
- Android 端收录（分享目标/热键）、编辑、移动、整理、propose_move 拍板。
- 星标与状态的筛选/切换操作（展示仍在，见 FR2.2）。
- 签名 release、应用商店发行、多用户/多库。
- Mac 睡眠唤醒机制（Wake-on-LAN 等）。

## Open Questions

- OQ1 只读 API 协议形状（REST/JSON vs 其他）与端点细节——设计阶段（Code Generation）定。
- OQ2 Android minSdk / 目标设备 Android 版本与工程脚手架细节——设计阶段定。
- OQ3 B 站内嵌播放在 Android WebView 的可用性与降级（不支持时回退外链打开）——实现期验。
