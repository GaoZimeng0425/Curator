# Requirements Analysis Questions — 261122-android-viewer

> 已拍板前提（2026-11-22 用户裁决，不再重问）：Android 原生 Kotlin/Compose；经 Tailscale 在线直连 Mac 上的 Curator；不需要离线副本；首期只读预览（不做收录/编辑/整理/同步）。基础读面（目录树导航、条目列表、详情页 markdown 正文渲染）默认包含。

## Q1. [产品] 首期只读预览的功能边界（select all that apply）

除基础读面外，以下读面哪些进首期？每项都直接影响只读 API 的形状与客户端页面数量。

- A. 多词加权搜索（对齐 Mac 端 WikiQuery：标题/标签/链接/描述/正文加权，AND 语义）
- B. 封面图与预览图下发（favicon / og:image 经只读面取字节，列表网格卡片用）
- C. B 站视频详情页内嵌播放（WebView 播放器，对齐 Mac 端内嵌体验）
- D. 原文切换查看（隔离 WebView 加载原网页，对齐 Mac 端「正文|原文」）
- E. 星标与状态标识/筛选（starred、wants/tried/using/abandoned 四段）
- X. Other (please specify)

[Answer]: A, B, C, D；E（星标与状态筛选）首期不要——详情页只展示状态文字，不提供筛选（2026-11-22，Guide me）

## Q2. [产品] 只读连接的准入模型

只读 API 将监听 Tailscale 网卡（tailnet 内你的其他设备可达）。tailnet 是私有网，但准入模型决定误触面与吊销能力。

- A. 独立只读 token：App 设置页一键生成，Android 首次连接手动粘贴——与现有 /mcp 主 token 同构，权限面只读、可单独吊销（推荐）
- B. tailnet 内免鉴权：零配置体验最好，但 tailnet 内任何设备的任何应用都可读全部资料
- C. 用户名口令（Basic）：实现简单，但输入/轮换体验差
- X. Other (please specify)

[Answer]: Other——扫码对接，有没有鉴权都行（2026-11-22 原话）。落点：App 设置页生成 QR（内含 host+port+只读 token，一键可吊销），Android 扫码即连；token 与否由我代选——QR 内带 token，零输入成本换回吊销与防误触能力

## Q3. [产品] 首期设备与发行方式

决定 Android 工程的签名/构建配置与验收方式。

- A. 仅自用：debug APK 直接 sideload 到自己的手机/pad（推荐首期——最快可用，发布仪式后置）
- B. 签名 release APK：自有密钥签名，可分发/可留存安装
- C. 上应用商店：明确不首期，列此仅作完整选项
- X. Other (please specify)

[Answer]: A 仅自用——debug APK 直接 sideload 到自己的手机/pad（2026-11-22，Guide me）

## Q4. [产品] 首验主设备与适配优先

pad/手机都要兼容（WindowSizeClass 双布局），但首验与打磨的优先级影响验收顺序。

- A. 手机优先：单栏体验先打磨，pad 双栏随后兼容验收
- B. pad 优先
- C. 并重：同一构建双布局同轮验收
- X. Other (please specify)

[Answer]: A 手机优先——单栏体验先打磨，pad 双栏随后兼容验收（2026-11-22，Guide me）
