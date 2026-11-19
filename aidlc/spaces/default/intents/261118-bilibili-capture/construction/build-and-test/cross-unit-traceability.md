# 跨单元追溯 — bilibili-capture(Build and Test)

上游:三单元 traceability.json + units-generation/story-map。

## 链路核验

| Story | Unit | 功能设计 | 代码 | 测试钉桩 | 状态 |
|---|---|---|---|---|---|
| US1.1 归一 | u1 | BR1.1-1.3 | BilibiliVideoLink | BilibiliVideoLinkTests(14 含时长格式) | ✅ 全链 |
| US2.1 补全 | u1 | BR2.1/2.2 | MetadataFetcher B 站分支 | MetadataFetcherBilibiliTests(7)+ShortLinkResolution(2) | ✅ |
| US3.1 判重 | u1 | BR3.1(含 id 派生) | WikiCaptureService canonicalReroute | WikiCaptureServiceBilibiliTests(6) | ✅ |
| US4.1 播放 | u3 | PR4.1-4.6/五态 | VideoPlaybackArea+BilibiliPlayerView | InlinePlayerTests(14) | ✅ |
| US4.2 存量 | u3 | PR4.7/C2 回签 | videoSupport | 同上 | ✅(av 偏差显式记录) |
| US5.1 角标 | u2 | PR5.1-5.3 | DurationBadge | VideoPresentationTests(12) | ✅ |
| US5.2 meta 行 | u2 | PR5.4 | MetaSegment | 同上 | ✅ |
| US6.1 入口 | u1 | BR6.1 | 零入口改造+AgentManual | WikiCaptureService 桩测(任意载荷同径) | ✅ |

## 交叉面

- u2 依赖 u1 的 durationLabel/author 字段——实装核验(评审哈希级);
- u3 依赖 u1 的 BilibiliVideoLink 四函数——实装核验;C2 回签(2026-11-19)后三单元单口径;
- Design.swift u2/u3 增量按 token 前缀隔离(durationBadge*/play*),评审 hunk 级核验无互扰。

无孤儿、无缺口;全部 8 故事端到端落位。
