## Review

**Date:** 2026-10-27T05:31:36Z
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict:** NOT-READY
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/components.md > Part A > ItemStore.entities.LibraryItem.attributes | LibraryItem 属性清单缺「一句话用途」字段：FR1.3 要求技术栈条目含一句话用途，US1.6 AC1.6.1（填名称＋组合清单＋一句话用途）、US2.3 AC2.3.1（详情显示组合清单＋一句话用途＋笔记）、FR5.1／AC3.1.1（搜索覆盖名称／一句话／标签／URL）都依赖该字段，但 attributes 只有 type／title／url／capturedAt／tags／sourceSite／comboItems／body／imageFileRef／origin；body 语义已明示为文章正文（FR1.5、US5.2），不能承载 | 在 LibraryItem attributes 补上承载一句话用途的字段（例如 purpose），并确认搜索预计算把它纳入命中范围；若有意与既有字段合用需在目录中明示 | New |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/components.md > Part A > MigrationRunner（dependents 为空）与 Presentation（depends_on 五项） | 迁移的触发与展示路径未建模：MigrationRunner dependents 为 []（目录中无任何调用方），但其行为写「首启检测旧数据」，US4.1 AC4.1.1 要求首次启动自动执行、AC4.1.2 要求展示差异清单，Presentation 行为又含「迁移首启卡」——首启卡与差异清单的数据来源、迁移由谁拉起，在依赖图上均无落点（Presentation 依赖五个组件里不含 MigrationRunner） | 在目录中声明迁移交互路径：要么让 Presentation depends_on MigrationRunner（首启卡读取迁移状态与差异）并对称补 MigrationRunner.dependents，要么明确应用入口（组合根）为唯一触发方并把这一点写进 MigrationRunner 行为 | New |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/components.md > Part A > MetadataFetcher（Rationale 称「唯一网络边界」）与 ItemStore.entities.LibraryItem | 「既有头像拉取」无归属：NFR7 明确保留头像拉取（「除收录时的元数据抓取与既有头像拉取外不发起任何网络请求」），FR1.1 产品沿用既有语义（v0.1 卡片含 ProjectAvatar／Kingfisher，见 component-inventory），但 components.md 全文未提头像——LibraryItem 无 avatarURL 类属性，11 个组件无一声明头像的网络拉取与缓存，也没有任何外部依赖列出 Kingfisher；这与 MetadataFetcher「唯一网络边界、NFR7 白名单可审计」的说法矛盾 | 为头像指派归属：在 LibraryItem 补头像引用类属性，并指明由哪个组件负责头像拉取与缓存（列入其 external_dependencies）；或明确 v1 放弃头像并同步修订 NFR7 的表述，使「唯一网络边界」成立 | New |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/components.md > Part A > LibraryQuery.behaviour | LibraryQuery 行为写「搜索（预计算 searchText）」，但 LibraryItem 属性无 searchText，且 LibraryQuery 自述「无状态无 IO」无法预计算——该派生字段由谁、在哪一步生成（例如 ItemStore 发布快照时）未落 | 在目录中写明 searchText 预计算的发生位置（如 ItemStore 快照构建时派生），避免实现者自行猜测 | New |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/traceability.json > reverse | reverse 段条目 ShareExtension 标 N/A（无上游），但它已是 coverage 中 US1.5 的目标（「ShareExtension, CaptureServer」），有上游不应入 reverse；真正无上游的产物（如实体 MigrationReport）反未列出 | 删除 ShareExtension 的 reverse 条目；如需保留 reverse，改列确实无上游故事映射的产物 | New |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/inception/domain-design/domain-design-questions.md > 第二个问题（本地通道）标题 | 第二个问题缺「## Q2.」标题（文件中只有 Q1 有标题，第二个问题块直接以「背景：」开始），而 components.md 页眉与 ADR-002 均引用「Q2=A」，决策出处对应关系被削弱 | 为该问题补上「## Q2.」标题，与 ADR-002 的 Q2 引用一一对应 | New |

### 结构校验与覆盖核查（人工核验，阶段定义未列可运行的校验命令）

- 目录良构性全部通过：11 个组件名唯一（PascalCase）；所有 component:／owned_by: 引用均已声明；无自依赖；13 条 depends_on 边与 dependents 完全对称；依赖图无环（文字版与 mermaid 图一致，边数 13＝13）；基础设施／三方（SwiftData、URLSession、FileManager、本地 HTTP、扩展 API、AppKit）只出现在 external_dependencies。
- 实体捕获深度合规：3 个实体（LibraryItem／UserMark／MigrationReport）各有唯一 owner 与 identifier，仅属性名＋跨组件引用，无类型／校验／基数。
- ADR 合规：5 条 ADR 均含 Context／Decision／Consequences／Alternatives Rejected，每条至少两个被拒备选；ADR-001 与问答 Q1=A（单一 SwiftData 库）、ADR-002 与 Q2=A（本地 HTTP）一致。
- 一致性：20 个用户故事在 traceability.json 全部声明且 status OK，目标均指向真实组件；收件箱移除与报告通道退役在 ADR-005、Presentation（FR6.4）与 MigrationRunner（退役清单＋DailyReportParser 迁移专用保留）中落实，新目录无 DirectoryWatcher；project.md 硬约束体现良好（ADR-004 canonicalKey 沿用、md 永不写删、LibraryQuery 纯函数模式保留、UserStateStore 保留 inMemory 测试注入口）；无同步／协作／agent 接口等范围外组件。
- Presentation 依赖 5 个组件（ItemStore／UserStateStore／LibraryQuery／CaptureService／ImageStore）本身合理：读条目、读写状态、列表求值、收录提交、图片加载各属不同用途；问题在缺少与 MigrationRunner 的交互（见 Major 发现）。

### Summary

目录结构本身干净（对称、无环、实体归属清晰、故事全覆盖、ADR 完整），但三处覆盖缺口会让实现者猜答案：LibraryItem 缺「一句话用途」承载字段、「既有头像拉取」在组件与实体层均无归属、迁移的首启触发与差异展示路径未入依赖图；修齐这三点即可达到 READY。
