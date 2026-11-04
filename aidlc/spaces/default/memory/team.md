# Team-Level Rules

> This team's affirmed practices and corrections. Loaded after `org.md` as
> strict-additive guidance; contradictions with broader policy are rejected.
> Populated by the practices-discovery affirmation gate. Edit at the gate,
> not directly.

## Way of Working

我们（单人 + AI 协作）**单主干开发**：一切工作以 `main` 为基线与合入目标；每个功能块（AI-DLC Bolt）在 `bolt-<id8>_<slug>` 分支上开发，完成后 **squash 合并为 `main` 上的一个提交**（访谈 Q1=A 确认；与 `aidlc/spaces/default/memory/org.md` `## Way of Working` 框架默认一致）。

仓库现状佐证：全库仅 3 个提交（`ea21600` 基线、`87e755c` 与 `4cd7d73` AI-DLC 桥接），全部直落 `main`，无 merge commit（`git log --merges` 为空）、无其它分支（`git branch -a` 仅 `main`）；提交信息用小写类型前缀（`baseline:` / `bridge:`）。`aidlc/` 目录尚未入库（untracked）。

## Walking Skeleton

**开启（ON）**（访谈 Q2=A；与活动 scope `.claude/scopes/aidlc-feature.md` 的 `skeleton: on` 一致）：第一个交付单元做成可运行的端到端薄片。本意图的第一交付单元「内容模型与数据层（五类内容 + 迁移地基）」（`ideation/scope-definition/scope-document.md` 交付次序第 1 项）即该薄片：五类各打通一条「收 → 存 → 显 → 搜」端到端路径后再横向铺量；且第一版 Must 含**存量收藏迁移**，尽早用真实切片验证「两条数据通道」（md 事实来源 + SwiftData 用户状态，CodeKB `architecture.md` Key Design Decisions）上的风险。

端到端验证命令候选（维持 Lead 草案；Construction 阶段按流程正式记录人批）：本地 `xcodebuild test -scheme Curator`（scheme 见 `project.yml`），可加启动自检冒烟 `--curator-dump-stats --curator-autoquit`（CodeKB `code-quality-assessment.md` 记载的轻量冒烟通道）。

## Testing Posture

- **Methodology**: tdd
- **Methodology evidence**: 访谈 Q3=B 确认新功能采用 TDD——访谈意图优先于代码侧证据；现有存量代码（基线提交 `ea21600` 将实现与 20 个测试用例一次性入库、git 无红绿交替历史，用例呈契约钉桩形态）为 test-after 风格，增量变更一律按 TDD 执行。
- **Ordering**: 每个功能块内先写会失败的测试，再实现至测试通过，随后在保持全量测试绿的前提下重构。
- **质量门槛（本地执行，访谈 Q4=A）**: 不搭建 CI；每个功能块 squash 合入 `main` 前，**在本地运行全部测试并报告覆盖率**；**保留 80% 行覆盖率为目标门槛**（用户未选择降低标准的选项）。**Affirmed deviation**：框架默认（`aidlc/spaces/default/memory/org.md` `## Testing Posture`，feature scope 条目）的「合并前 CI 执行」由用户确认替换为「合并前本地执行」（来源：访谈 Q4）。
- 存量测试基线：`CuratorTests/CuratorTests.swift` 20 用例 / 5 套件，全部 `@MainActor`、`UserStateStore(inMemory: true)` 隔离（零磁盘副作用），5 个日报样例以 bundle 资源充当格式契约测试；既有全量套件在每次合入前保持绿。已知缺口：UI 层（Views/）零测试；`LibraryStore.scan()` 的目录遍历/权限拒绝路径未测；当前真实覆盖率数值未知（仓库无 xccov/覆盖率配置，见 `code-quality-assessment.md`）。

## Guard Policy

<!-- Affirmed by the team. Mode: strict, relaxed, or off. Strict here holds for every intent, whatever one person asks in chat; relaxed or off here applies to every intent whose policy came from its scope, unless project.md or the person sets another; changing this line changes it. A section under the retired Change Control heading, written by an earlier release, is still read. -->

## Deployment

无部署目标；**发布 = 本地构建 + 打包流程**（访谈 Q5=X 自定义）。模式参照用户在访谈中提供的另一项目 NemoNotch `build.sh`（**参考模式，非照抄**）：为 Curator 建本地打包脚本，步骤为 `xcodebuild archive` → 导出 `.app` → 自签证书 `codesign` → 打 DMG → 安装到 `/Applications` 并重启应用；单架构可选（arm64 / x86_64）；版本号取 git tag、build 号取 commit 数。Curator 侧的证书名、目标名等专有取值在脚本落地时自定，不沿用 NemoNotch 的取值。

`org.md` `## Deployment` 的 deploy-on-merge / staging / production 门禁**不适用**（无 staging/production 环境存在；第一版范围亦排除云同步/分享，`ideation/scope-definition/scope-document.md`）。Curator 是本地 macOS 单机应用（CodeKB `business-overview.md`：单人使用、md 只读、无网络同步）：仓库无任何 CI/CD 配置（`.github/workflows` 不存在），现签名为本地开发证书（`project.yml` `CODE_SIGN_IDENTITY: "octok-dev"`）；版本标识在 `project.yml`（当前 `CFBundleShortVersionString` 0.1.0 + `CFBundleVersion` 1）。回滚 = 退回上一提交重新构建安装。

## Code Style

截至 practices-discovery 时点仓库无 linter/formatter 配置（`.swiftlint.yml`、`.swiftformat` 均不存在——记录缺失即证据）。**访谈 Q6=B + 中途补充确认：格式化用 SwiftFormat，静态检查用 SwiftLint——两者组合，均本地运行、不入 CI**（本就没有 CI）。分工明确：**SwiftFormat 管格式**（缩进、换行、空格等代码排版，用户本地已安装该工具）、**SwiftLint 管规则**（命名、惯用法等静态检查，本次引入）；配置文件（`.swiftformat`、`.swiftlint.yml`）在相应功能块落地时建立。

从代码实测（`Curator/App/CuratorApp.swift`、`Curator/Stores/LibraryStore.swift`、`CuratorTests/CuratorTests.swift`、`code-structure.md` 代码模式节）归纳的现行约定：

- Swift 6.0，app target 默认 `MainActor` 隔离 + approachable concurrency，测试 target 默认 `nonisolated`（`project.yml` settings）
- 无状态逻辑用 `enum` 命名空间 + static 函数（`DailyReportParser`/`LibraryQuery`/`URLNormalizer`/`LibraryBuilder`/`LinkOpener`），不建单例
- 可观察对象 `@Observable` + `.environment()` 注入，视图统一 `@Environment(X.self)` 读取；过滤/排序收敛在纯函数查询层，store 不持查询结果
- 4 空格缩进、`// MARK: -` 分节；中文文档注释密度高且**写「为什么」不写「是什么」**（如 `CuratorApp.swift` 启动 150ms 延迟的 AppKit 重入断言注释、`LibraryStore.swift` 头注释「md 文件是事实来源，本类型永不写它们」）
- 中文 UI 字符串直写代码，无本地化表；全仓库 TODO/FIXME/HACK 为 0
- 唯一第三方依赖 Kingfisher（8.x，SPM）单点使用；新增依赖属访谈级决策
## Forbidden

<!-- Team-specific forbidden patterns -->

## Mandated

<!-- Team-specific mandates -->

## Corrections

<!-- Self-learning loop appends here. -->
