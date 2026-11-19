# 技术栈决策 — u2-video-presentation

| 面 | 决策 | 依据 |
|---|---|---|
| UI 框架 | SwiftUI(既有视图体系内扩展) | CodeKB |
| 图片链路 | Kingfisher 既有(不新增调用面,仅消费成功回调) | 约束 T7 |
| 样式 | 全部 Design.swift token(durationBadge*/metaMono) | DESIGN §0 |
| 测试 | XCTest 值驱动(shouldShow/metaSegments 纯函数),写而不执行 | 测试契约 custom |

无待定项;无新 ADR(设计决策已由 refined-mockups 阶段与评审裁定承载)。
