# 交互规格 — bilibili-capture(组件级,component-spec-template 格式)

## DurationBadge(网格卡时长角标)

| Field | Value |
|---|---|
| Component | DurationBadge |
| Description | 视频封面右下角时长胶囊,仅图成功且有 duration 时显示 |
| Category | display |

### States

| State | Description | Trigger |
|---|---|---|
| hidden(默认) | 不渲染 | 无 duration / 封面未成功 |
| visible | 黑 60% 胶囊+白字 | 封面加载成功 |

### Props / Inputs

| Prop | Type | Required | Default | Description |
|---|---|---|---|---|
| duration | Int? | yes | — | 秒;nil 即隐藏 |
| imageLoaded | Bool | yes | false | 封面成功才显示 |

### Accessibility

| Requirement | Implementation |
|---|---|
| Role | 装饰性(.accessibilityHidden)——时长已在详情 meta 行以文字呈现 |
| Contrast | 白字于黑 60% scrim,≥4.5:1(依 Design.Palette.badgeScrim 提案 opacity 0.6) |

## VideoPlaybackArea(详情播放区)

| Field | Value |
|---|---|
| Component | VideoPlaybackArea |
| Description | 16:9 三态容器:封面态/播放态/不可用态 |
| Category | display |

### States

| State | Description | Trigger |
|---|---|---|
| cover(默认) | KFImage 封面+中央播放键;无 WebView | 打开详情 |
| playing | WKWebView 嵌入播放器(autoplay) | 点击播放键 |
| unavailable | 封面压暗+文案+「在 B 站打开」 | 加载失败/明确拒绝 |
| unloaded | 整区随条目切换/浮层收起销毁 | 切条目、Esc |

### Props / Inputs

| Prop | Type | Required | Default | Description |
|---|---|---|---|---|
| item | WikiItem | yes | — | 取 cover/duration/url |
| playerURL | URL? | derived | — | 由 item.url 现场解析 BV;nil=b23 存量退化 |

### Accessibility

| Requirement | Implementation |
|---|---|
| Play button | Button,aria 标签「站内播放」;Tab 聚焦(琥珀焦点环既有)、Enter 触发;44pt 触达 |
| 不可用回退 | 文字+按钮(非仅颜色);按钮即既有打开原链动作 |
| WebView 内部 | B 站播放器自身控件,不在本项目 a11y 范围 |

### Responsive Behaviour(macOS 单平台)

| 场景 | Behaviour |
|---|---|
| 列表模式详情 | 播放区贴内容宽,16:9 |
| 网格浮层详情 | 同上(浮层宽 detailPanelWidth=420 既有) |
| 紧凑/常规密度 | 不受密度影响(媒体区固定 16:9) |

## MetaLine 扩展(US5.2)

非新组件:既有 meta 行追加 ` · {author} · {durationLabel}` 两段;nil 段跳过;数字 monospacedDigit 既有口径。

## 键盘总表

| 键 | 行为 | 来源 |
|---|---|---|
| Tab | 播放键/「在 B 站打开」可聚焦 | 新增(系统默认) |
| Enter | 触发播放/打开原链 | 新增(系统默认) |
| Esc | 收起浮层并停播(卸载 WebView) | 既有浮层行为 + 卸载联动 |
