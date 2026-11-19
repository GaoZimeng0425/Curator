# 技术栈决策 — u1-bilibili-capture-pipeline

上游:CodeKB technology-stack/dependencies、约束 T7(零新增第三方依赖)。

## 决策:零新增,全用既有栈

| 面 | 决策 | 依据 |
|---|---|---|
| 网络访问 | 既有 URLSession(MetadataFetcher 会话工厂,ephemeral+禁缓存) | CodeKB;复刻 GitHubRepoDetection 先例,ADR-001 |
| JSON 解码 | Codable(既有 fetchGitHubRepo 同款 JSONDecoder 模式) | CodeKB |
| 字段存储 | 既有 WikiItem/FrontmatterCodec/FileStore(md 事实来源) | 约束 T3 |
| 第三方依赖 | **零新增**(不引任何 B 站 SDK/网络库) | 约束 T7、ADR-001 |
| 并发 | 既有 async/await + MainActor 编排(WikiCaptureService) | CodeKB |

无待定项、无替代方案争议(单一可行路径,不立 ADR——ADR-001/003 已覆盖边界决策)。
