# 领域设计问卷 — bilibili-capture

> 边界决策均为技术向、可由先例与约束推导,按授权代答;每条注明推导链与被拒选项(详见 decisions.md ADR)。

## Q1. [架构] B 站元数据分支放哪?

- A. 内嵌 MetadataFetcher(照 GitHubRepoDetection 先例:检测 enum + API 分支同文件,get() 私有收口零暴露)
- B. 独立 BilibiliVideoService 组件,MetadataFetcher 转调
- X. Other (please specify)

[Answer]: A(代答:ADR-001;先例一致 + 出网收口不破)

## Q2. [架构] 判重归一动哪层?

- A. 编排层(WikiCaptureService)canonical 二次判重;URLNormalizer 一字不动
- B. URLNormalizer 内特判 B 站(全局生效)
- X. Other (please specify)

[Answer]: A(代答:ADR-003;B 会改动全部存量条目 key,违反「存量 id 不变」AC3.1.3)

## Q3. [架构] 播放器 WebView 生命周期?

- A. 懒加载独立实例(点击创建、切条目/Esc 销毁),不复用正文渲染池(关 JS)
- B. 常驻复用池实例
- X. Other (please specify)

[Answer]: A(代答:ADR-002;内存纪律 NFR4 + JS 需求差异 T8)

## Q4. [架构] 视频特化数据放哪?

- A. WikiItem 增 author/duration 两个通用可选字段,ItemType 闭集不动
- B. 新增 ItemType case
- X. Other (please specify)

[Answer]: A(代答:ADR-004;约束 T4 明令存量类型不扩展)

## Q5. [架构] UI 新组件边界?

- A. 两个:DurationBadge(卡片角标)、VideoPlaybackArea(播放区三态,内含 WKWebView 封装);分别挂既有 WikiGridCard/WikiDetailView
- B. 合成一个大 VideoCard 组件
- X. Other (please specify)

[Answer]: A(代答:随宿主卡片/详情各自演进,变更率不同;精化线框 interaction-spec 已按此规格化)
