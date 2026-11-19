# Project-Level Rules

> Project-specific specialisation and corrections. Loaded after `org.md` and
> `team.md` as strict-additive guidance; contradictions with broader policy
> are rejected. Populated by practices-discovery and the self-learning loop.
>
> Use sparingly: most teams don't need a project layer. Reach for it
> only when this specific project needs stable, durable guidance beyond the
> team practice (for example, package-specific release checks or an additional
> regression suite for a legacy component).

## Way of Working

<!-- Project-specific specialisation. Example: -->
<!-- This monorepo requires package-scoped branch names and a package owner -->
<!-- review in addition to the team's normal merge policy. -->

## Walking Skeleton

<!-- Project-specific specialisation. Example: -->
<!-- The walking skeleton must exercise the legacy service adapter as well -->
<!-- as the new service boundary. -->

## Testing Posture

<!-- Project-specific specialisation. -->

- build.sh 内联全量双栈门且默认必跑（--skip-gates 仅限冒烟/调试，正式发布禁止使用）——无 CI 单人场景下这是「发布=门全绿」的唯一强制位，不得为提速跳过。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:e1488d39fd8ec0bc1829c045300d9a8574f067eb8b704e5adb18b8cdb4569d4f -->

## Guard Policy

<!-- Project-specific. Mode: strict, relaxed, or off. Strict here holds for every intent, whatever one person asks in chat; relaxed or off here applies to every intent whose policy came from its scope, unless the person sets another; changing this line changes it. A section under the retired Change Control heading, written by an earlier release, is still read. -->

## Deployment

<!-- Project-specific specialisation. -->

## Code Style

<!-- Project-specific specialisation. -->

## Tech Stack

<!-- Technology choices locked for this project. -->

## Decided

<!-- Decisions made in earlier stages that should not be re-asked. -->
<!-- Format: DECIDED: [decision] (Stage [slug], [date]) -->

## Scope Overrides

<!-- Custom scope rules for this project. -->

## Forbidden

<!-- Populated by practices-discovery affirmation gate. -->
<!-- Format: NEVER [behavior] (affirmed [date]) -->
<!-- Example: NEVER throw exceptions across service layer boundaries (affirmed 2026-05-17) -->

- NEVER 写三本手册的 md 文件——md 是事实来源，应用侧永远只读（证据：`Curator/Stores/LibraryStore.swift` 头注释「md 文件是事实来源，本类型永不写它们」；CodeKB `business-overview.md`「md 文件是事实来源，应用只读、永不写」） (affirmed 2026-10-27)

- NEVER 破坏收件箱「邮件契约」语义：点开详情即已阅离箱（状态标记是可选第二步）、收件箱浏览期成员按进入时快照保持（已读行不消失、防点击跳变）、标为未读保留既有状态（证据：`CuratorTests.swift` `UserStateStoreTests.testViewMarksTriaged`（含「重复点开不重复写」断言）、`LibraryQueryTests.testInboxVisitListKeepsReadItems`（注释明示「快照是唯一成员来源」回归钉死）、`testMarkUnread`；CodeKB `architecture.md` Key Design Decisions「收件箱邮件契约」） (affirmed 2026-10-27)

- NEVER 删除、跳过（skip）或放宽既有 XCTest 用例与 fixture 断言来让变更变绿——契约红灯时修实现或升级契约，不得削弱契约（证据：`CuratorTests.swift:285-294` 回归测试注释；fixtures 上游格式漂移即失败的设计意图，CodeKB `code-quality-assessment.md`） (affirmed 2026-10-27)

- NEVER 直接编辑 `Curator.xcodeproj/project.pbxproj` 或 `Curator.xcscheme`——它们是生成物，手工修改会被下次生成覆盖（证据：CodeKB `dependencies.md`；仓库根 `project.yml` 为构建配置唯一事实来源） (affirmed 2026-10-27)

- NEVER 用户不明确点名就运行任何测试——单测(`xcodebuild test` 的 CuratorTests)与 e2e/UI 测试(CuratorUITests / XCUI)都包括在内;有测试需求时先问用户(来源:仓库根 AGENTS.md「测试纪律」原文,2026-11-12 用户指令亲写;背景:测试宿主是未签名 Debug 构建,跑单测会触发「文稿」文件夹的系统授权弹窗,且历史上自行跑测试产生过环境红绿噪音) (affirmed 2026-11-18) (affirmed 2026-11-18)

- NEVER 绕过 `FileStore` 直写/直删资料库文件树,或在 `FileStore` 之外另建第二事实来源——磁盘上的 markdown 文件树是唯一事实来源,一切写路径收口 `FileStore`(同卷 tmp+rename 原子写;删除 = 废纸篓);资料库只经应用修改(界面 / MCP / 扩展收录都走 `WikiLibrary`),应用不轮询、不监听外部文件变更(证据:`Curator/Wiki/FileStore.swift` 头注释「文件树存储(事实来源唯一写盘面)……md 原子写……删除=移入废纸篓」、`Curator/Wiki/WikiLibrary.swift` 头注释「资料库运行时(文件树事实来源)……所有落盘经 FileStore(原子写)。资料库只经应用修改」、CodeKB `business-overview.md`「资料库只经应用修改(2026-11-14 用户裁决)」;project.md 既有 NEVER「写三本手册的 md 文件」的现役核正版——md 只读事实源原则延续,证据从旧 `LibraryStore.swift` 头注释改指现役 FileStore/WikiLibrary) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- NEVER 删除、跳过(skip)或放宽既有 XCTest / Vitest 用例与 fixture 断言来让变更变绿——契约红灯时修实现或升级契约,不得削弱契约(证据:CodeKB `code-quality-assessment.md` fixtures 策略与契约测试形态;AGENTS.md 2026-11-12 同向重申「不得跳过/放宽用例」;project.md 既有 NEVER 的现役核正版,范围并入 extension 侧 Vitest) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- NEVER 直接编辑 `Curator.xcodeproj/project.pbxproj` 或 `Curator.xcscheme`——它们是 XcodeGen 生成物,手工修改会被下次生成覆盖(证据:CodeKB `dependencies.md`;仓库根 `project.yml` 为构建配置唯一事实来源;与上方 ALWAYS「经 project.yml 变更构建配置」成对) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

## Mandated

<!-- Populated by practices-discovery affirmation gate. -->
<!-- Format: ALWAYS [behavior] (affirmed [date]) -->
<!-- Example: ALWAYS use Result<T,E> for fallible operations in service layer (affirmed 2026-05-17) -->

- ALWAYS 为解析、归并、收件箱/查询语义的行为变更在 `CuratorTests/` 增补或更新 XCTest 契约用例（改行为必改/增测试，不允许只改实现）（证据：现有 20 用例即以此方式钉住三源格式、旧格式回填、边界容错与收件箱语义，`CuratorTests/CuratorTests.swift` 全文；CodeKB `code-quality-assessment.md`「fixtures 策略……良好的契约测试实践」） (affirmed 2026-10-27)

- ALWAYS 在测试中用 `UserStateStore(inMemory: true)` 隔离 SwiftData、用 bundle fixtures 提供输入，测试不得产生磁盘副作用（证据：全部现有套件的既定模式，`CuratorTests.swift:213`、`:307`；fixtures 经 `project.yml` 以资源打进测试 bundle） (affirmed 2026-10-27)

- ALWAYS 把用户状态挂载在 `URLNormalizer.key` 派生的规范 key 上；任何归一化/归并 key 推导的变更必须附带存量 SwiftData 状态的兼容评估与迁移方案（证据：CodeKB `code-quality-assessment.md` 技术债 #1「改动归一化或 key 推导会让 SwiftData 存量状态失联，无迁移机制」；`CuratorTests.swift:193` 钉死规范 key 与扫描顺序无关；本意图 Must 含存量收藏迁移，`ideation/scope-definition/scope-document.md`） (affirmed 2026-10-27)

- ALWAYS 通过修改 `project.yml` 后重新生成工程来变更构建配置（target、依赖、scheme、签名等）（证据：`project.pbxproj` 与 `Curator.xcscheme` 为 XcodeGen 生成物，CodeKB `dependencies.md`「构建依赖关系」明示直接改 pbxproj 会被覆盖） (affirmed 2026-10-27)

- ALWAYS 为收录、解析、归位、查询、MCP 语义的行为变更同步增补或更新契约测试用例——改行为必改/增测试,不允许只改实现;Swift 侧落 `CuratorTests/`,extension 侧落 `extension/tests/`(Vitest)(证据:Swift 251 用例 + Vitest 49 用例即以此方式钉住三源格式、收录契约、通道语义与 MCP 行为,CodeKB `code-quality-assessment.md`;project.md 既有 ALWAYS 的现役核正版——范围从旧「解析/归并/收件箱」扩到现役收录/归位/MCP 面) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- ALWAYS 测试用临时目录注入隔离磁盘副作用、用 bundle fixtures 提供输入,测试不得污染真实容器或用户数据(证据:CodeKB `code-quality-assessment.md`「临时目录注入替代真实容器(沿 u3 惯例);fixture 驱动(Fixtures/ 5 个真实格式日报 md)」;project.md 既有 ALWAYS「UserStateStore(inMemory: true) 隔离 SwiftData」的现役核正版——SwiftData 已退役,隔离手段换为临时目录注入,原则不变) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- ALWAYS 条目身份与判重 key 从 `URLNormalizer` 归并后的 canonicalKey 恒定推导(SHA256 前 4 字节 = 8 位 hex id);任何归一化/key 推导的变更必须附带存量条目 id 稳定性与判重连续性的评估(证据:CodeKB `business-overview.md`「同一 URL 重复收录不建新条目(URLNormalizer 归并协议/www/尾斜杠/.git/大小写后 SHA256 前 4 字节)」、`architecture.md` Key Design Decisions #1「id 从 canonicalKey 恒定推导,move 不断链」;project.md 既有 ALWAYS「URLNormalizer.key 挂载 + SwiftData 迁移评估」的现役核正版——SwiftData 状态层已退役,需评估的对象换成文件树存量条目的 id/判重连续性) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- ALWAYS 通过修改 `project.yml` 后重新生成工程(`xcodegen generate`)来变更构建配置(target、依赖、scheme、签名等);动了文件/目录结构后同样先 `xcodegen generate`(证据:CodeKB `dependencies.md`、`project.yml` 为构建配置唯一事实来源,`Curator.xcodeproj/project.pbxproj` 与 `Curator.xcscheme` 均为 XcodeGen 生成物;AGENTS.md 2026-11-12 验证口径) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

- ALWAYS 以 `xcodegen generate` + `xcodebuild build` 编译通过作为改代码的验证口径;界面效果由用户在检查点眼验,不自测 UI(来源:仓库根 AGENTS.md「测试纪律」,2026-11-12 用户指令亲写;CodeKB `code-quality-assessment.md`「测试纪律」节同口径在案) (affirmed 2026-11-18) (affirmed 2026-11-18)

## Corrections

<!-- Project-specific corrections from human feedback. -->
<!-- Format: NEVER/ALWAYS [behavior] (learned [date]) -->
- CONDITIONAL 阶段按「本机即唯一环境」解读执行；AWS 模板四问映射为不适用项，产物落为本机盘点+逐项实测（12 项验证矩阵），与 deployment-pipeline 的零开放问题模式一致。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:e0fd0df3c561f0201c46faec560cb331943b8e1fc51ba2876c453128f0d2e08a -->
- 跳过 Step 3「Provision target AWS environments using IaC」——零云设施无 IaC 可跑（三份 infrastructure-specification 同口径 IaC=不适用），以工具链实测命令替代供给验证。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:1d368877b5de49285affc17d0705a323874768157a12bb1f70ac5986fd1962f9 -->
- 盘点为一次性实测快照（非漂移检测）——无云端可漂移，本机环境漂移面=工具链升级，留待 build.sh 每次发布时前置门自然复检。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:3b50a38986d149433b3c2be1818ee0d291d0d8d92f1e1a0804fce36fd0067a63 -->
- CuratorUITests AX audit 偶发失败的既定处理：第三方覆盖窗（NemoNotch/crisp.app 等）会拦截 XCUITest 事件合成导致偶发红——先隔离复跑同用例确认偶发，再整体重跑取干净全绿；不得跳过/放宽用例（NEVER 规则），如频发可在发布前暂退覆盖窗类应用。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:d451ac5799f348e5632da40011a697773e834f908d994c4750d1b25d4bded4fb -->
- 发布/部署日志如实记录失败趟（根因+处置）而非只记成功趟；build.sh 陷阱两条：xcodebuild -resultBundlePath 不覆盖既有文件须先 rm -rf；bash 变量引用后勿直接跟全角字符（会被吸进变量名），一律用 ${VAR} 形式。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:cc4ee0cc3ff9184a345dcd08ae27b72d7320c2651bccfe94525f1f4abb56cb6b -->
- 单人单机项目的事故响应产物如实收敛：升级矩阵写「本人+时间盒、无更高层」而非虚列联系人/值班；RPO 无自动备份要如实声明（第一版范围排除），md 事实源永不写删为零损失面——不发明不存在的组织与灾备能力。 (learned 2026-11-01) <!-- cid:261026-unified-library:incident-response:8cac29f64ab076bd209129d1b181aede2d307be426443767508ddfc363de1cd5 -->
