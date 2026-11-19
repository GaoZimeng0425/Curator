# 架构决策记录 — bilibili-capture(领域设计)

## ADR-001: B 站元数据分支内嵌 MetadataFetcher

- **Context**:需要站点专属元数据获取;仓库已有 GitHubRepoDetection 先例(API 分支+回落);NFR1 要求全部出网经 `get()` 私有收口。
- **Decision**:照 GitHub 先例——检测 enum(BilibiliVideoLink)+ API 分支进 MetadataFetcher,不建独立服务组件。
- **Consequences**:正向:先例一致、`get()` 无需暴露、改动集中;负向:MetadataFetcher 文件增大(以 MARK 分节缓解)。
- **Alternatives Rejected**:独立 BilibiliVideoService(需跨文件暴露收口或复制网络策略,破坏唯一出网点审计性)。

## ADR-002: 播放器懒加载独立 WebView 实例

- **Context**:回看需 player.bilibili.com 嵌入(JS 必开);正文渲染复用池显式关 JS;NFR4 内存纪律。
- **Decision**:点击播放键才创建独立 WKWebView(nonPersistent、JS 开),切条目/Esc 即销毁;不复用正文池。
- **Consequences**:正向:零常驻内存、配置隔离;负向:每次起播有 WebView 初始化延迟(百毫秒级,可接受)。
- **Alternatives Rejected**:常驻复用池实例(与关 JS 的池冲突,另建池增复杂度,收益仅省首播延迟)。

## ADR-003: canonical 判重在编排层二次判重,URLNormalizer 不动

- **Context**:b23/BV 同视频需判重归一(FR3);URLNormalizer.key 派生全部存量条目 id(AC3.1.3 锁定不变)。
- **Decision**:WikiCaptureService 内:原始 URL 判重未命中→抓取返回 canonicalURL→以 canonical 重派生 id 二次判重→命中 existing/未命中以 canonical 落盘。
- **Consequences**:正向:存量零影响、归一逻辑局限于 B 站路径;负向:存量重复条目不合并(AC3.1.4 已声明边界)。
- **Alternatives Rejected**:URLNormalizer 内特判 B 站域名(全局改写 key 推导,全部存量条目 id 漂移,违反锁定约束)。

## ADR-004: 视频特化走独立字段,ItemType 闭集不动

- **Context**:条目需要 UP 主/时长;ItemType 五类闭集「存量保留,不扩展」(约束 T4)。
- **Decision**:WikiItem 增 `author: String?`、`duration: Int?` 通用可选字段;FrontmatterCodec 同步。
- **Consequences**:正向:存量兼容(nil 缺省)、字段通用(未来 YouTube 可复用);负向:类型维度无视频专属筛选(用既有 type=videoLink 已够)。
- **Alternatives Rejected**:新增 ItemType case(违反闭集约束,且 videoLink 语义已覆盖)。
