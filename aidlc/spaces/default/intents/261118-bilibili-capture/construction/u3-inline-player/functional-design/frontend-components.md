# 前端组件规格 — u3-inline-player(v3)

设计真相:精化线框 M2 + interaction-spec + design-system-mapping;五态口径(与 functional-spec v3 一致)。

## VideoPlaybackArea(新,详情页挂点)

| Field | Value |
|---|---|
| Component | VideoPlaybackArea |
| Description | 16:9 播放区五态:hidden/degraded/cover/playing/unavailable |
| Category | display |
| 宿主 | WikiDetailView 描述与正文之间 |

- 输入:`item: WikiItem`;`videoSupport(from:)` 纯函数定起步态(BV 直链 playable/av·b23 degraded/其它 hidden);
- cover 态:KFImage 封面(失败退 SiteLogoView)+ 中央播放键(playButtonSize 44pt,hover scale 1.06/0.15s,焦点环既有,背景 playButtonScrim 黑40%,标签「站内播放」);无 cover → 退化胶囊;
- playing 态:原位换 BilibiliPlayerView;
- unavailable 态:有 cover → 封面+unavailableScrim(黑40%)+文案(unavailableText 13pt 次要色)+「在 B 站打开」(次要按钮样式);无 cover → 胶囊行内文案替换形态;**点击只开浏览器,不变态**;
- degraded 态:胶囊(站点图标+「在 B 站打开」);点击开浏览器,不变态;
- 卸载:item.id 变化/Esc → 全态销毁归零。

## BilibiliPlayerView(新,WebView 封装)

- NSViewRepresentable:WKWebView configuration javaScriptEnabled=true、websiteDataStore=.nonPersistent(独立实例,ADR-002/T8);
- 导航裁决:`allowsMainFrameNavigation(navigation:isFirstLoad:)` 纯函数(对齐 MarkdownHTML 先例):首载 allow;外部 link-activation cancel+NSWorkspace 打开;*.bilibili.com 续载 allow;
- 生命周期:static dismantleNSViewCoordinator → webView.stopLoading()(评审 Minor-6);导航结果回调上抛(didFail/timeout 计时/httpRejected 信号)供 unavailable 判定。

## Design token 新增

Palette.unavailableScrim(black 0.4)/Palette.playButtonScrim(black 0.4)/Metrics.playButtonSize(44)/playIconScale(1.06)/Animation.playButtonHover(smooth 0.15)/Typography.unavailableText(13pt 次要色,即复用 detailSecondary 字号口径);播放区圆角=既有 Radius.lg。

## 键盘/无障碍

播放键与「在 B 站打开」系统 Button(键盘可达);播放键 accessibilityLabel「站内播放」;WebView 内部控件属 B 站播放器(如实声明范围);Esc 停播经浮层既有行为联动。
