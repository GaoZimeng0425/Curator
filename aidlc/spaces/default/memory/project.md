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

- build.sh 内联全量三栈门（Swift / extractor / Android）且默认必跑（--skip-gates 仅限冒烟/调试，正式发布禁止使用）——无 CI 单人场景下这是「发布=门全绿」的唯一强制位，不得为提速跳过。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:e1488d39fd8ec0bc1829c045300d9a8574f067eb8b704e5adb18b8cdb4569d4f -->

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

- NEVER 单独主动运行任何测试——`xcodebuild test`(CuratorTests 单测)与 e2e/UI 测试(CuratorUITests / XCUI)都包括在内,用户明确点名才单独跑,有测试需求时先问用户;唯一例外是每轮改动后自动执行的 `./build.sh`,其发布前门带跑全量单测(门 A Swift / 门 A″ extractor / 门 B Android),不需另行点名,失败修到绿;e2e / UI 测试永远只有用户明确点名才跑,build.sh 也不含它们(来源:仓库根 AGENTS.md「测试纪律」,2026-11-12 用户指令、2026-11-21 修订;背景:测试宿主曾是未签名 Debug 构建,单独跑单测会触发「文稿」文件夹的系统授权弹窗,且历史上自行跑测试产生过环境红绿噪音) (affirmed 2026-11-18) (affirmed 2026-12-23)

- NEVER 绕过 `FileStore` 直写/直删资料库文件树,或在 `FileStore` 之外另建第二事实来源——磁盘上的 markdown 文件树是唯一事实来源,一切写路径收口 `FileStore`(同卷 tmp+rename 原子写;删除 = 废纸篓);资料库只经应用修改(界面 / MCP / 各收录通道都走 `WikiLibrary`)。**唯一例外(2026-12-23 用户裁决):GitHub 同步**(`Curator/Sync/`,规格见 `design/requirements-20261105/requirements.md` §4.5)可以用 git 直接改资料库目录,含首次接入时的克隆 / 关联与补建 `.gitignore`;取回远端改动或克隆完成后,由 `WikiLibrary.refresh()` 重新读盘。例外只到这里:`Curator/Sync/` 之外的代码不得用 git 或其他方式直接改资料库目录,同步也不得绕开 git 去增删改条目。应用不轮询、不监听资料库目录的文件变更,只在启动、切换根目录、手动重试和上述同步之后读盘;同步的定时取回查的是远端仓库,不是轮询本地文件。三本手册的 md 应用侧仍然永不写(并自 2026-10-27 旧条)(证据:`Curator/Wiki/FileStore.swift` 头注释「文件树存储(事实来源唯一写盘面)……md 原子写……删除=移入废纸篓」、`Curator/Wiki/WikiLibrary.swift` 头注释「资料库运行时(文件树事实来源)……所有落盘经 FileStore(原子写)。资料库只经应用修改」、CodeKB `business-overview.md`「资料库只经应用修改(2026-11-14 用户裁决)」、`Curator/App/CuratorApp.swift` 中 `syncCenter.onRemoteChanges` 调 `library.refresh()`) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- NEVER 删除、跳过(skip)或放宽既有 XCTest / Vitest 用例与 fixture 断言来让变更变绿——契约红灯时修实现或升级契约,不得削弱契约(证据:CodeKB `code-quality-assessment.md` fixtures 策略与契约测试形态;AGENTS.md「门 A 失败照常修到绿」;Vitest 用例现位于 `extractor/tests/`) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- NEVER 直接编辑 `Curator.xcodeproj/project.pbxproj` 或 `Curator.xcscheme`——它们是 XcodeGen 生成物,手工修改会被下次生成覆盖(证据:CodeKB `dependencies.md`;仓库根 `project.yml` 为构建配置唯一事实来源;与上方 ALWAYS「经 project.yml 变更构建配置」成对) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-11-18)

## Mandated

<!-- Populated by practices-discovery affirmation gate. -->
<!-- Format: ALWAYS [behavior] (affirmed [date]) -->
<!-- Example: ALWAYS use Result<T,E> for fallible operations in service layer (affirmed 2026-05-17) -->

- ALWAYS 为收录、解析、归并、归位、查询(含待整理)、MCP 语义的行为变更同步增补或更新契约测试用例——改行为必改/增测试,不允许只改实现;Swift 侧落 `CuratorTests/`,extractor 侧落 `extractor/tests/`(Vitest)(证据:现有 Swift 503 用例 + Vitest 9 用例(2026-12-23)即以此方式钉住收录契约、通道语义与 MCP 行为,CodeKB `code-quality-assessment.md`;「归并」与「待整理」(旧称收件箱)并自 2026-10-27 旧条) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- ALWAYS 测试用临时目录注入隔离磁盘副作用、用固定样本提供输入(现役样本写在测试代码里;旧日报 bundle fixtures 已随 `04d7136` 删除),测试不得污染真实容器或用户数据(证据:CodeKB `code-quality-assessment.md`「临时目录注入替代真实容器(沿 u3 惯例)」;SwiftData 已退役,2026-10-27 旧条的 `UserStateStore(inMemory: true)` 隔离手段随之作废,原则不变) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- ALWAYS 条目身份与判重 key 从 `URLNormalizer` 归并后的 canonicalKey 恒定推导(SHA256 前 4 字节 = 8 位 hex id);任何归一化/key 推导的变更必须附带存量条目 id 稳定性与判重连续性的评估与迁移方案(证据:CodeKB `business-overview.md`「同一 URL 重复收录不建新条目(URLNormalizer 归并协议/www/尾斜杠/.git/大小写后 SHA256 前 4 字节)」、`architecture.md` Key Design Decisions #1「id 从 canonicalKey 恒定推导,move 不断链」;SwiftData 状态层已退役,评估对象由 2026-10-27 旧条的 SwiftData 存量状态换成文件树存量条目的 id/判重连续性,「迁移方案」并自旧条) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- ALWAYS 通过修改 `project.yml` 后重新生成工程(`xcodegen generate`)来变更构建配置(target、依赖、scheme、签名等);动了文件/目录结构后同样先 `xcodegen generate` 再跑 `./build.sh`(证据:CodeKB `dependencies.md`、`project.yml` 为构建配置唯一事实来源,`Curator.xcodeproj/project.pbxproj` 与 `Curator.xcscheme` 均为 XcodeGen 生成物;AGENTS.md「每轮改动的验证口径」) (affirmed 2026-11-18,基线 2026-10-27) (affirmed 2026-12-23)

- ALWAYS 每轮改动后自动执行 `./build.sh` 作为改代码的验证口径,不需要用户提醒,失败修到绿才算本轮完成;不允许 `xcodebuild build`,不启动 DerivedData 里的 Debug 产物,不为看效果额外拉起 Curator 实例,交付只认 build.sh 装进 `/Applications` 的那一份;界面效果由用户在检查点眼验,不自测 UI(来源:仓库根 AGENTS.md「每轮改动的验证口径」,2026-11-21 与 2026-11-24 用户指令) (affirmed 2026-11-18) (affirmed 2026-12-23)

## Corrections

<!-- Project-specific corrections from human feedback. -->
<!-- Format: NEVER/ALWAYS [behavior] (learned [date]) -->
- CONDITIONAL 阶段按「本机即唯一环境」解读执行；AWS 模板四问映射为不适用项，产物落为本机盘点+逐项实测（12 项验证矩阵），与 deployment-pipeline 的零开放问题模式一致。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:e0fd0df3c561f0201c46faec560cb331943b8e1fc51ba2876c453128f0d2e08a -->
- 跳过 Step 3「Provision target AWS environments using IaC」——零云设施无 IaC 可跑（三份 infrastructure-specification 同口径 IaC=不适用），以工具链实测命令替代供给验证。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:1d368877b5de49285affc17d0705a323874768157a12bb1f70ac5986fd1962f9 -->
- 盘点为一次性实测快照（非漂移检测）——无云端可漂移，本机环境漂移面=工具链升级，留待 build.sh 每次发布时前置门自然复检。 (learned 2026-11-01) <!-- cid:261026-unified-library:environment-provisioning:3b50a38986d149433b3c2be1818ee0d291d0d8d92f1e1a0804fce36fd0067a63 -->
- CuratorUITests AX audit 偶发失败的既定处理（仅在用户点名跑 UI 测试时适用，build.sh 不含它们）：第三方覆盖窗（NemoNotch/crisp.app 等）会拦截 XCUITest 事件合成导致偶发红——先隔离复跑同用例确认偶发，再整体重跑取干净全绿；不得跳过/放宽用例（NEVER 规则），如频发可在发布前暂退覆盖窗类应用。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:d451ac5799f348e5632da40011a697773e834f908d994c4750d1b25d4bded4fb -->
- 发布/部署日志如实记录失败趟（根因+处置）而非只记成功趟；build.sh 陷阱两条：xcodebuild -resultBundlePath 不覆盖既有文件须先 rm -rf；bash 变量引用后勿直接跟全角字符（会被吸进变量名），一律用 ${VAR} 形式。 (learned 2026-11-01) <!-- cid:261026-unified-library:deployment-execution:cc4ee0cc3ff9184a345dcd08ae27b72d7320c2651bccfe94525f1f4abb56cb6b -->
- 单人单机项目的事故响应产物如实收敛：升级矩阵写「本人+时间盒、无更高层」而非虚列联系人/值班；RPO 无自动备份要如实声明（第一版范围排除），md 事实源永不写删为零损失面——不发明不存在的组织与灾备能力。 (learned 2026-11-01) <!-- cid:261026-unified-library:incident-response:8cac29f64ab076bd209129d1b181aede2d307be426443767508ddfc363de1cd5 -->
