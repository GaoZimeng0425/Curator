# 工作单元 — bilibili-capture

上游输入:组件目录 `inception/domain-design/components.md`、ADR `decisions.md`、需求 `requirements.md`、故事 `stories.md`。

## Units(单元定义)

| Unit ID | Directory | 名称 | kind | 复杂度 | 部署模型 |
|---|---|---|---|---|---|
| U1 | u1-bilibili-capture-pipeline | B 站收录管线 | library | M | 内嵌(随 app) |
| U2 | u2-video-presentation | 视频呈现层 | ui | S | 内嵌(随 app) |
| U3 | u3-inline-player | 内嵌播放器 | ui | M | 内嵌(随 app) |

### U1 u1-bilibili-capture-pipeline(**走通骨架单元**)

- **边界与职责**:BilibiliVideoLink(识别/归一/播放地址纯函数)、MetadataFetcher 的 B 站 API 分支与短链解析(ADR-001)、WikiCaptureService 的 canonical 二次判重与字段映射(ADR-003)、WikiItem 的 author/duration/durationLabel、FrontmatterCodec 新键、AgentManual 更新。
- **交付**:收一条 b23 链接(任意入口)→ `_inbox` 出现 canonical BV 条目、元数据齐全;同视频换链接再收 → 判重 existing——端到端可运行、可眼验的最小闭环(骨架要求)。
- **约束**:出网全走既有 get() 收口(NFR1);存量 id 零影响(AC3.1.3);契约测试与实现同批交付、默认不跑(实践口径)。

### U2 u2-video-presentation

- **边界与职责**:DurationBadge(角标)、WikiGridCard/WikiDetailView 挂点、meta 行追加段、Design 的 durationBadge* token。
- **交付**:网格卡时长角标 + 详情 meta 行,随字段出现自动生效。
- **约束**:视图零魔法数(DESIGN.md §0);纯呈现零网络零存储。

### U3 u3-inline-player

- **边界与职责**:VideoPlaybackArea 三态(封面/播放/不可用)+ WKWebView 封装(懒加载,ADR-002)+ Design 的 play* token。
- **交付**:详情页点播放键站内观看;不可用回退「在 B 站打开」;存量条目兼容(AC4.2.x)。
- **约束**:JS 开独立实例不复用正文池(T8);卸载停播(NFR4)。

## Notes

- 单一可执行 app(macOS),三单元均内嵌部署——「部署模型」仅描述代码归属,无独立交付物;
- U1 骨架先行是拓扑事实(唯一无依赖单元);经济顺序(先做哪个、是否并行 u2/u3)由 Delivery Planning 裁定,本文件不预判。
