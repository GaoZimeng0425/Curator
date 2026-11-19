# 故事-单元映射 — bilibili-capture

## Story Map(逐故事)

| Story | Unit(s) | Directory |
|---|---|---|
| US1.1 收藏 B 站链接自动归一 | U1 | u1-bilibili-capture-pipeline |
| US2.1 收录自动补全元数据 | U1 | u1-bilibili-capture-pipeline |
| US3.1 同视频不重复成条 | U1 | u1-bilibili-capture-pipeline |
| US4.1 详情页直接播放 | U3 | u3-inline-player |
| US4.2 存量条目播放兼容 | U3 | u3-inline-player |
| US5.1 网格卡时长角标 | U2 | u2-video-presentation |
| US5.2 详情 meta 行补全 | U2 | u2-video-presentation |
| US6.1 任意入口行为一致 | U1 | u1-bilibili-capture-pipeline |

## 跨单元关切

- Design token:U2(durationBadge*)与 U3(play*)各自携带,无共享新 token;
- NFR 约束(NFR1-6)横切三单元,落各单元功能设计。

## 单元内实现次序(建议,非经济裁定)

- U1:BilibiliVideoLink 纯函数(含测试)→ WikiItem/FrontmatterCodec 字段 → MetadataFetcher B 站分支 → WikiCaptureService 判重编排 → AgentManual;
- U2:Design token → DurationBadge → 卡片挂点 → meta 行;
- U3:Design token → WKWebView 封装 → VideoPlaybackArea 三态 → 降级回退。

## 覆盖核验

8/8 故事已分配;每单元均有行(U1×4、U2×2、U3×2);无未分配故事、无空单元。
