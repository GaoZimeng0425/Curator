# 架构决策记录（ADR）— Curator 统一资料库

> 领域设计阶段产出。每条含 Context/Decision/Consequences/Alternatives Rejected（Inception 守则）。

## ADR-001: 单一 SwiftData 库承载五类条目与用户状态

- **Context**：报告通道迁移后停用（需求 Q4），五类条目需要应用侧持久化归宿；v0.1 中条目只是 md 的内存镜像、状态在 SwiftData。project.md ALWAYS 规则要求用户状态挂 URLNormalizer 规范 key 且 key 变更需附迁移评估。
- **Decision**（领域设计 Q1=A）：条目（LibraryItem）与用户状态（UserMark）进**同一个 SwiftData ModelContainer**；canonicalKey 沿用 URLNormalizer 语义作为条目标识与状态挂载点；两个组件（ItemStore/UserStateStore）共享容器但代码所有权分离。
- **Consequences**：①单一数据通道，迁移与备份简单；②状态与条目仍按 key 弱关联（条目消失状态保留语义不变）；③容器 schema 变更需一次性迁移（首启迁移器一并处理）；④共享容器使两个 store 的 schema 演进耦合（单人项目可接受）。
- **Alternatives Rejected**：双库并行（两容器：保留 v0.1 形态但跨容器无事务、备份复杂，单人场景收益为零）；JSON 文件库（延续文件事实来源思路，但并发写/搜索/增量更新都要手搓，SwiftData 已在用）。

## ADR-002: 本地 HTTP 服务作为扩展/分享收录通道

- **Context**：Chromium 扩展（wxt）与系统分享菜单需要把页面数据（含正文、图片）送进主应用；Curator 为本地单机应用。
- **Decision**（领域设计 Q2=A）：主应用运行期在 **127.0.0.1 随机端口**起本地 HTTP 服务，启动期生成一次性 token；扩展经配置注入 token 后 `fetch` 提交（POST /capture，JSON 含可选正文/图片）；仅回环监听。
- **Consequences**：①wxt 侧实现最简（标准 fetch）；②分享菜单目标复用同通道（应用未运行时先拉起再提交）；③主应用未运行时扩展只能报失败（明确不排队，US5.1/AC5.1.2）；④需要端口/token 的生命周期管理（token 泄漏风险限于本机）。
- **Alternatives Rejected**：Native Messaging（宿主进程与主应用之间仍需一条本地通道，双层复杂度）；URL scheme + 文件队列（免监听但大数据传递受限、无成功回执）。

## ADR-003: 收录编排与边界组件分离（CaptureService + MetadataFetcher + ImageStore）

- **Context**：四个收录入口（面板/拖拽/分享/扩展）共用编排逻辑；网络与文件系统是有失败语义的边界。
- **Decision**：CaptureService 为唯一编排点（类型识别规则、判重、落库时序）；MetadataFetcher（唯一网络边界，失败降级裸链接）与 ImageStore（唯一文件写边界，原子写+缩略图）独立成组件。
- **Consequences**：类型/判重规则单点维护；NFR7 联网白名单与 NFR4 原子写纪律各自可审计；代价是多一层组件间接（内部函数级调用，成本小）。
- **Alternatives Rejected**：单一 CaptureService 大组件（网络/文件细节渗入编排，降级与原子写纪律分散）；各入口各自落库（规则四份、判重不一致）。

## ADR-004: canonicalKey 沿用 URLNormalizer 语义作为条目判重与状态挂载键

- **Context**：project.md ALWAYS 规则（key 稳定性）+ FR7.4（迁移不改归并结果）。
- **Decision**：新库条目标识 canonicalKey 直接沿用 v0.1 `URLNormalizer.key` 推导与 `keys.min()` 归并语义；迁移按同一 key 写入，归并结果与迁移前一致。
- **Consequences**：存量 SwiftData 状态零失联（同 key）；判重（FR2.5）免费获得（同 URL 同 key）；URL 归一化规则的任何未来变更仍受 ALWAYS 规则约束（需附兼容评估）。
- **Alternatives Rejected**：新造 UUID 主键 + key 索引（多一层映射，迁移与判重都要 join）；按 (type,url) 复合判重（同 URL 跨类型重复，违背 FR2.5 单条目语义）。

## ADR-005: 收件箱模式移除、报告管线并入迁移器退役

- **Context**：需求 Q3（收件箱对用户无用，移除）与 Q4（报告一次性迁移后停用）；收件箱「邮件契约」测试与对应 NEVER 规则随模式退役（需求评审 R-01 开放发现的处置起点）。
- **Decision**：收件箱视图/命令/契约用例随 FR6.4 移除（退役清单在 US4.3 AC4.3.4 落实）；DailyReportParser 不再服务运行时——仅作为 MigrationRunner 的内部依赖保留；DirectoryWatcher 与报告目录设置随 FR6.3 退役。
- **Consequences**：运行时不再监听文件系统（条目唯一写路径是收录与迁移）；「邮件契约」两条 NEVER 规则的适用对象消失（实现期随退役清单重申/修订，回写 project.md）；解析器代码在迁移器内保持可测（fixtures 契约继续钉住解析行为）。
- **Alternatives Rejected**：保留报告通道与手动收录共存（Q4 已否决——双通道复杂度无收益）；迁移后立即删除解析器代码（失去幂等重跑能力，违背 FR6.2 可重试）。
