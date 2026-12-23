# Team-Level Rules

> This team's affirmed practices and corrections. Loaded after `org.md` as
> strict-additive guidance; contradictions with broader policy are rejected.
> Populated by the practices-discovery affirmation gate. Edit at the gate,
> not directly.

## Way of Working

我们(单人 + AI 协作)**单主干开发**:一切工作以 `main` 为基线与合入目标;每个功能块(AI-DLC Bolt)在 `bolt-<id8>_<slug>` 分支上开发,完成后 **squash 合并为 `main` 上的一个提交**(基线访谈 Q1=A 确认;与 `aidlc/spaces/default/memory/org.md` `## Way of Working` 框架默认一致)。

仓库现状佐证(2026-11-18 重扫):`main` 上 30+ 提交全部直落、**零 merge commit**(`git log --merges` 计数为 0);本地虽存在 `refactor/native-ui` 分支引用,但它没有 `main` 之外的提交(已完全包含于 `main`,是历史工作分支的残留引用,不是未合并的长寿分支)。提交信息用小写类型前缀(`feat:` / `fix:` / `perf:` / `refactor:` / `style:` / `docs:` / `chore:`)。`aidlc/` 工作区已入库(`d61cc06` 起持续提交审计流水)。

## Walking Skeleton

**开启(ON)**(基线访谈 Q2=A;与活动 scope `.claude/scopes/aidlc-feature.md` 的 `skeleton: on` 一致):第一个交付单元做成可运行的端到端薄片,走通真实链路后再横向铺量。

既有实践佐证(2026-11 重扫):unified-library 意图即按此执行——`e9b9d7f`「unified-library — v2 bare skeleton UI, capture pipeline, wiki, detail B-fix」先落骨架(收录管线 → 文件树落盘 → 界面呈现的最小闭环),其后的 20+ 提交才在骨架上铺量(原生感 UI 重构、网格模式、MCP 双代际、设置重排等)。基线草案中的「两条数据通道(md 事实来源 + SwiftData 用户状态)」表述已过时:现行架构是**文件树即数据库**(CodeKB `architecture.md` Key Design Decisions #1,SwiftData 旧层已于 2026-12-01 随 `04d7136` 整体删除),薄片要验证的主风险面相应收敛为「文件树事实来源的唯一写盘面(FileStore;GitHub 同步是唯一例外,见 project.md `## Forbidden`)是否端到端走通」。

端到端验证命令候选(正式取值按 Construction 阶段流程人批):仓库根 `./build.sh`——每轮改动后本就自动执行它(见下节 Testing Posture),内含门 A 全量单测与装机后的冒烟自检 `--curator-dump-stats --curator-autoquit`(退出码 0 且有统计输出为过)。不用 `xcodebuild build`,也不单独跑 `xcodebuild test`。

## Testing Posture

- **Methodology**: custom
- **Methodology evidence**: 契约测试与实现同步交付,**测试的执行收口到 build.sh**——行为变更须同步增补/更新契约用例(设计时先钉语义,「改行为必改/增测试」的纪律不变);测试不单独主动跑,每轮改动后自动执行 `./build.sh`,由其发布前门带跑全量单测(门 A `xcodebuild test` Swift 全量 / 门 A″ extractor vitest+coverage / 门 B Android `testDebugUnitTest`),失败修到绿才算本轮完成。单独跑任何测试须用户明确点名;e2e / UI 测试(CuratorUITests / XCUI)永远只有用户明确点名才跑,build.sh 也不含它们。日常开发不逐条用例走红绿重构循环,故不取 tdd 名义,以 custom 如实记录这一「编写照契约纪律、执行收口 build.sh」的口径。裁定依据:仓库根 `AGENTS.md`「每轮改动的验证口径」(2026-11-21 用户指令,2026-11-24 补充禁止 `xcodebuild build`)与「测试纪律」(2026-11-12 用户指令,2026-11-21 修订),均晚于基线访谈 Q3=B 的 TDD 确认;背景:测试宿主曾是未签名 Debug 构建,单独跑单测会触发「文稿」文件夹的系统授权弹窗,且历史上自行跑测试产生过环境红绿噪音。build.sh 内联三栈门(Swift / extractor / Android,含测试门)默认必跑、`--skip-gates` 仅限冒烟/调试、正式发布禁止(project.md `## Testing Posture` 既有规则,2026-11-01 learned,继续有效)。
- **Ordering**: 每个功能块内,行为变更与契约用例的增补/更新**同批交付**(先钉或同步钉语义,不允许只改实现);每轮改动后自动执行 `./build.sh`(动了文件/目录结构先 `xcodegen generate`),全绿才是本轮的验证完成线,界面效果由用户在检查点眼验、不自测 UI。不允许 `xcodebuild build`,不启动 DerivedData 里的 Debug 产物。测试失败时修实现或升级契约,NEVER 删除、跳过或放宽用例与 fixture 断言来让变更变绿(project.md 既有 NEVER,继续有效)。
- **质量门槛与覆盖率**: 维持基线访谈 Q4=A 的裁定——不搭 CI,质量门在本地 build.sh 发布前门;80% 行覆盖率保留为**目标值**(访谈确认未降),现状如实:build.sh 门 A 开 `-enableCodeCoverage YES`(xcresult 留档)、extractor 走 vitest coverage-v8、Android 门不产出覆盖率,其中只有 extractor 设了最低阈值(`extractor/vitest.config.ts` 行覆盖率 80%,不达标即门 A″ 失败),Swift 与 Android **无最低阈值门**,覆盖率数值由发布时人工查看留档。
- 存量测试基线(2026-12-23):Swift 单测 503 用例、1 跳过、0 失败(build.sh 门 A 当日日志),53 个测试文件,较大的套件为 WikiMCPServer 28、SourceBrowser 23、MetadataFetcher 23、RemoteRead 22、GitHubSyncCenter 21、WikiFrontmatterCodec 19、CaptureServer 17、RemoteReadBrowseFace 17、BilibiliClient 16、ShareSubmission 15;extractor Vitest 1 文件 9 用例;Android 单测 16 文件 88 用例;UI lite audit 2 文件 6 用例(仅用户点名才跑)。2026-11-18 基线里的 MigrationRunner / LibraryCoreStore / ImageStore / DailyReportParser 等套件已随旧层删除(`04d7136`),extension 侧套件已随扩展壳删除(`f19edc8`;仅 extractor 用例迁到 `extractor/tests/`)。已知缺口:macOS XCTest 缺 `performAccessibilityAudit`,UI 测试降级为标签/命中区 lite 走查(偏差说明在文件头);Swift 与 Android 覆盖率无阈值门(见上)。

## Guard Policy

<!-- Affirmed by the team. Mode: strict, relaxed, or off. Strict here holds for every intent, whatever one person asks in chat; relaxed or off here applies to every intent whose policy came from its scope, unless project.md or the person sets another; changing this line changes it. A section under the retired Change Control heading, written by an earlier release, is still read. -->

## Deployment

无部署目标;**发布 = build.sh 本地构建 + 打包安装**(基线访谈 Q5=X 自定义)。基线时点的「模式参照 NemoNotch、脚本待落地」已完成落地:仓库根 `build.sh`(2026-12-23 最新修改)是现行唯一发布入口,也是每轮改动后的验证入口,完整流水线为——

**发布前门(本地三栈门,默认必跑;`--skip-gates` 仅限冒烟/调试,正式发布禁止)**:门 C 格式(`swiftformat --lint` + extractor `npx prettier --check`)→ 门 D 静态检查(`swiftlint`)→ 门 A Swift 全量单测(`xcodebuild test -scheme Curator`,`-enableCodeCoverage YES`,xcresult 留档;scheme 只含 CuratorTests,不含 UI 测试)→ 门 A′ extractor 类型检查(`tsc --noEmit`)→ 门 A″ extractor 测试(`vitest --coverage`)→ 门 B Android(`./gradlew :app:assembleDebug :app:testDebugUnitTest`)。

**发布主体**:① `xcodebuild archive`(Release,`CODE_SIGNING_ALLOWED=NO` 无签名编译——Xcode 27 对 App Group entitlement 索要 profile 会挡构建,见 `project.yml` 注释)→ ② 导出 `.app` → ③ 自签证书 `codesign`(`octok-dev`,.appex 先签、主 app 后签,`--deep --strict` 校验)→ ④ 打 DMG(keep-last 轮换)→ ⑤ 安装 `/Applications`(recreate,结束旧进程时不误杀 `--mcp` 转发进程)→ 冒烟自检(`--curator-dump-stats --curator-autoquit`,退出码 0 且有统计输出为过)→ 重启正式实例(最多试 5 次)。

版本取值:版本 = 最后一个 git tag(无 tag 回退 0.1.0),build 号 = commit 数(environment-inventory V8 约束)。

`org.md` `## Deployment` 的 deploy-on-merge / staging / production 门禁**不适用**(无 staging/production 环境存在):仓库无任何远端 CI/CD 配置(`.github/workflows` 不存在),Curator 是本地 macOS 单机应用(CodeKB `business-overview.md`:单人使用、本地文件树);GitHub 同步(需求 §4.5)只同步资料库数据,不是部署环境;Android 端(`android/`)在 build.sh 里只构建与跑单测,不装机。回滚 = 重装 `.build/Curator.previous.dmg`(冒烟失败时 build.sh 的提示),或退回上一提交重新构建安装。

## Code Style

**SwiftFormat 管格式 + SwiftLint 管规则,两者组合、均本地运行、不入 CI(本就没有 CI),并进 build.sh 发布前门(门 C / 门 D)**——基线访谈 Q6=B + 中途补充确认的裁定维持;基线时点「配置文件待落地」已完成:**配置已落地**(CodeKB `code-quality-assessment.md` + 文件实测):

- **`.swiftformat`**:swiftversion 6.0、indent 4、stripunusedargs closure-only、排除 `.dd/aidlc/.git/Curator.xcodeproj`。
- **`.swiftlint.yml`**:included 白名单三目录(Curator / CuratorTests / ShareExtension——共源 ShareExtension 不豁免 lint);`trailing_comma` 整条关闭(规则内联 disabled 写法无效,注释在案);`force_try` 降 warning(存量 `try!` ×5 为 NSRegularExpression 静态字面量,编译期可证合法);`identifier_name` min_length 1(存量单字符闭包参数);`line_length` 160/280。
- **extractor 侧**(npm 子包 `extractor/`;浏览器扩展壳已于 2026-11-22 删除):prettier 默认配置(仅 `.prettierignore`),`npx prettier --check .` 进门 C;`tsc --noEmit` 进门 A′;无 eslint。
- 校准哲学(配置注释原文):「样式规则迁就 v0.1 存量风格,不为 lint 重写既有代码;缩进与格式交给 SwiftFormat,避免两工具打架」。

从代码实测(CodeKB `code-structure.md` 代码模式节,2026-11-18)归纳的现行约定:

- Swift 6.0 严格并发:app target 默认 `MainActor` 隔离(`SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`)+ Approachable Concurrency;纯函数/纯 IO 层显式 `nonisolated`(FileStore、FrontmatterCodec、ChannelDirectoryStore 等),跨线程收敛用 actor(PreviewImageResolver)或自有串行队列。
- 无状态逻辑一律 `enum` 命名空间 + static 函数(FrontmatterCodec/WikiQuery/WikiID/WikiSlug/URLFixup/CaptureTypeInference 等,全库最一致约定),不建单例。
- 状态对象 `@Observable @MainActor final class` 经 `.environment()` 注入视图树(WikiLibrary、WikiCaptureService 等);依赖严格单向,**视图不碰 FileStore**(读写全经 WikiLibrary)。
- 4 空格缩进、`// MARK: -` 分节;中文「为什么」注释密度极高且带依据编号(BR/NFR/ADR/fd/AC + 日期/用户裁决)——注释即微型 ADR;性能注释带实测数据与日期。
- 中文 UI 字符串直写代码,无本地化表;全仓库 TODO/FIXME/HACK 为 0(2026-11-18 实测)。
- 第三方依赖(SPM,Package.resolved 锁定):Kingfisher 8.13.0(网格卡片图)、Pulse 1.1.0(错误留痕,零网络)、swift-cmark 0.9.0(markdown 渲染)+ 传递 swift-log;extractor 侧生产依赖为 @mozilla/readability 与 turndown(含 @types/turndown)。新增依赖属访谈级决策(Pulse/cmark 均经 nfr-design/设计决策引入)。
## Forbidden

<!-- Team-specific forbidden patterns -->

## Mandated

<!-- Team-specific mandates -->

## Corrections

<!-- Self-learning loop appends here. -->
