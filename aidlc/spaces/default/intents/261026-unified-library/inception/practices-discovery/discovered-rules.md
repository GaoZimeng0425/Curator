# Discovered Rules — Curator（Lead 草案，待访谈确认）

> 仅收录**仓库/测试中有硬证据**的约束；每行附证据出处。人文确认发生在访谈与 affirmation gate；确认后回写 `aidlc/spaces/default/memory/team.md` 与 `project.md` 的 `## Mandated` / `## Forbidden`。我拿不准是否真属硬约束的条目一律降级为 `evidence.md` 的候选项，不入本表。

## Mandated

- ALWAYS 为解析、归并、收件箱/查询语义的行为变更在 `CuratorTests/` 增补或更新 XCTest 契约用例（改行为必改/增测试，不允许只改实现）（证据：现有 20 用例即以此方式钉住三源格式、旧格式回填、边界容错与收件箱语义，`CuratorTests/CuratorTests.swift` 全文；CodeKB `code-quality-assessment.md`「fixtures 策略……良好的契约测试实践」）
- ALWAYS 在测试中用 `UserStateStore(inMemory: true)` 隔离 SwiftData、用 bundle fixtures 提供输入，测试不得产生磁盘副作用（证据：全部现有套件的既定模式，`CuratorTests.swift:213`、`:307`；fixtures 经 `project.yml` 以资源打进测试 bundle）
- ALWAYS 把用户状态挂载在 `URLNormalizer.key` 派生的规范 key 上；任何归一化/归并 key 推导的变更必须附带存量 SwiftData 状态的兼容评估与迁移方案（证据：CodeKB `code-quality-assessment.md` 技术债 #1「改动归一化或 key 推导会让 SwiftData 存量状态失联，无迁移机制」；`CuratorTests.swift:193` 钉死规范 key 与扫描顺序无关；本意图 Must 含存量收藏迁移，`ideation/scope-definition/scope-document.md`）
- ALWAYS 通过修改 `project.yml` 后重新生成工程来变更构建配置（target、依赖、scheme、签名等）（证据：`project.pbxproj` 与 `Curator.xcscheme` 为 XcodeGen 生成物，CodeKB `dependencies.md`「构建依赖关系」明示直接改 pbxproj 会被覆盖）

## Forbidden

- NEVER 写三本手册的 md 文件——md 是事实来源，应用侧永远只读（证据：`Curator/Stores/LibraryStore.swift` 头注释「md 文件是事实来源，本类型永不写它们」；CodeKB `business-overview.md`「md 文件是事实来源，应用只读、永不写」）
- NEVER 破坏收件箱「邮件契约」语义：点开详情即已阅离箱（状态标记是可选第二步）、收件箱浏览期成员按进入时快照保持（已读行不消失、防点击跳变）、标为未读保留既有状态（证据：`CuratorTests.swift` `UserStateStoreTests.testViewMarksTriaged`（含「重复点开不重复写」断言）、`LibraryQueryTests.testInboxVisitListKeepsReadItems`（注释明示「快照是唯一成员来源」回归钉死）、`testMarkUnread`；CodeKB `architecture.md` Key Design Decisions「收件箱邮件契约」）
- NEVER 删除、跳过（skip）或放宽既有 XCTest 用例与 fixture 断言来让变更变绿——契约红灯时修实现或升级契约，不得削弱契约（证据：`CuratorTests.swift:285-294` 回归测试注释；fixtures 上游格式漂移即失败的设计意图，CodeKB `code-quality-assessment.md`）
- NEVER 直接编辑 `Curator.xcodeproj/project.pbxproj` 或 `Curator.xcscheme`——它们是生成物，手工修改会被下次生成覆盖（证据：CodeKB `dependencies.md`；仓库根 `project.yml` 为构建配置唯一事实来源）
