# 技术栈决策 — u3-inline-player

| 面 | 决策 | 依据 |
|---|---|---|
| 播放器容器 | 系统 WKWebView(WebKit),零新增依赖 | ADR-002/T7 |
| 图片 | Kingfisher 既有(cover 态封面) | 既有 |
| 导航裁决 | 纯函数(对齐 MarkdownHTML 先例判别结构) | 评审 Major-3/R-04 |
| 测试 | XCTest 值驱动(videoSupport/shouldBecomeUnavailable/allowsMainFrameNavigation),写而不执行 | 测试契约 custom |

无新 ADR(ADR-002 已覆盖容器决策;C2 回签记录于契约文件)。
