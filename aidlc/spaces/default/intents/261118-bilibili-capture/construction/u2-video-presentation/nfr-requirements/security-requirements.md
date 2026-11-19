# 安全需求 — u2-video-presentation

上游:requirements NFR5、约束 T5/T7。

## NFR-S1 零出网零存储写

- 本单元纯呈现:不出网、不写库、不触碰 FileStore;唯一外部内容消费=既有 Kingfisher 图链路(已在 u1 之前的既有面)。
- 验证:code review 断言本单元改动零出网/零 FileStore 引用。

## NFR-S2 文本渲染安全

- author/durationLabel 均经 SwiftUI 原生 Text 渲染(自动转义);无 HTML/WebView 面;无用户输入注入面。
- 验证:无新增 WebView/AttributedString 解析(code review)。

## NFR-S3 依赖面

- 零新增第三方依赖(约束 T7);仅 SwiftUI + 既有 Kingfisher 视图调用。
