# Practices Discovery — Evidence（访谈确认整合稿）

> 记录本阶段检查了什么、每条实践主张推断自何处、访谈六项决定与参考材料到达记录、未消除的不确定性。上游逆向覆盖以 CodeKB 六件消耗物为准（见文末）。

## 检查了什么（命令与输出要点）

- `git log --oneline -20` / `git log --format='%h %ad %s' --date=short`：仅 3 个提交——`ea21600 2026-10-25 baseline: Curator v0.1 + AI-DLC 2.11.1 project config`、`87e755c 2026-10-25 bridge: expose aidlc skills to ZCode via .zcode/skills symlinks`、`4cd7d73 2026-10-25 bridge: port aidlc hooks interception layer to ZCode hooks config`
- `git branch -a`：仅 `main` 一个分支；`git log --merges --oneline`：空（无 merge commit）→ Way of Working「单人直落 main、线性历史」的直接证据
- `git status --short --branch`：`## main`（干净），`aidlc/spaces/default/codekb/` 与 `aidlc/spaces/default/intents/` 为 untracked（AI-DLC 记录尚未入库）
- `git log -1 --format=%H`：`4cd7d738018486f8769652609183119452c9ba27`（时间戳锚点）
- `ls -d .github .github/workflows .swiftlint.yml .swiftformat`：全部 No such file or directory → **无 CI、无 lint 配置，缺失即证据**（另经全仓库浅层 find 交叉确认无其它 CI yaml）
- `date -u +%Y-%m-%dT%H:%M:%SZ`：`2026-10-27T02:21:22Z`（本机时区为 2026-10-26，UTC 已跨日）

## 检查了什么（文件）

- `project.yml`（XcodeGen）：Swift 6.0；macOS 15.0+；app target `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor` + `SWIFT_APPROACHABLE_CONCURRENCY: YES`，测试 target `nonisolated`；本地开发签名 `octok-dev`；唯一外部包 Kingfisher `from: "8.0.0"`（SPM，无 Package.resolved 入库）；版本 0.1.0；测试 target 经 TEST_HOST 宿主注入、Fixtures 按资源打包
- `CuratorTests/CuratorTests.swift`（359 行全读）：20 用例 / 5 套件（URLNormalizer 1、DailyReportParser 6、LibraryBuilder 3、LibraryQuery 6、UserStateStore/AppModel 4），全部 `@MainActor` + `UserStateStore(inMemory: true)`；含带「回归」注释的收件箱快照用例与「邮件契约」注释
- `CuratorTests/Fixtures/`：5 个 md 样例（android/macos/ph/旧格式/edge-cases）
- `Curator/App/CuratorApp.swift`（头部）、`Curator/Stores/LibraryStore.swift`（头部）：风格与「为什么」注释文化的一手抽样
- `.claude/scopes/aidlc-feature.md`：`skeleton: on`、`guard_policy: off`、sensors/learnings/summary/plan-approval on、collaborators off
- `aidlc/spaces/default/memory/{org,team,project}.md`：org.md 为框架默认（trunk-based + squash、deploy-on-merge、feature scope 80% 行覆盖底线 + 合入前 CI、Code Style 依赖项目级 linter 配置）；team.md / project.md 均为空模板（本次 affirmation 将首次填充）
- 本意图上游：`ideation/intent-capture/intent-statement.md`、`ideation/scope-definition/scope-document.md`（feature scope、五类内容、迁移 Must、无硬日期）
- `inception/practices-discovery/memory.md`：阶段 memory 存根（无已有观察）

## 每条主张的推断依据

| 主张（team-practices.md 节） | 依据 |
|---|---|
| Way of Working：单主干 main、功能块 squash 合入 | 访谈 Q1=A 确认；仓库佐证（git 三提交全在 main、无 merges、无其它分支）；org.md 默认 trunk-based + squash |
| Walking Skeleton：ON | 访谈 Q2=A；scope 文件 `skeleton: on`；scope-document 交付次序第 1 项即数据层+迁移地基，适合最小切片 |
| Testing Posture：tdd | 访谈 Q3=B（意图优先于代码证据）；存量代码呈 test-after（`ea21600` 实现与测试一次性入库，无红绿历史）——增量按 TDD |
| Testing Posture 门槛：本地执行 + 80% 行覆盖目标 | 访谈 Q4=A；org.md feature scope 底线（80% + 合并前 CI）中的「CI 执行」被用户确认替换为「本地执行」（affirmed deviation，来源访谈 Q4）；80% 未降低 |
| Deployment：本地构建 + 打包发布 | 访谈 Q5=X 自定义；NemoNotch `build.sh` 参考模式（见下节到达记录）；仓库无 CI/CD、本地开发签名、单机应用、第一版排除云同步/分享 |
| Code Style：SwiftFormat（格式化）+ SwiftLint（静态检查）组合，本地跑 | 访谈 Q6=B + 中途补充「本地已安装 SwiftFormat」；仓库此前无任何 lint/formatter 配置（缺失即证据）；现行风格约定为一手抽样 + CodeKB code-structure/code-quality-assessment |

## 访谈结果（Guide me 模式，6/6 已答）

1. **Q1 Way of Working = A**：单主干 `main`，每个功能块 squash 合并为一个提交（确认 Lead 草案建议）。
2. **Q2 Walking Skeleton = A**：要——第一个交付单元做成可运行的端到端薄片（skeleton ON）；验证命令候选维持草稿（`xcodebuild test -scheme Curator` + `--curator-dump-stats/--curator-autoquit` 冒烟）。
3. **Q3 Testing Methodology = B**：**TDD——新功能先写测试再实现**（覆盖 Lead 草案的 test-after 建议；访谈意图优先于代码证据；存量代码仍为 test-after，增量按 TDD）。
4. **Q4 质量门槛 = A**：本地门槛——不搭 CI；每个功能块 squash 合并前在本地跑全部测试并报告覆盖率；**保留 80% 行覆盖率为目标门槛**（未选降低标准的选项 C）；框架默认「合并前 CI 执行」确认为 affirmed deviation，替换为「合并前本地执行」。
5. **Q5 Deployment = X 自定义**：本地构建 + 打包发布流程（模式详见到达记录）。
6. **Q6 Code Style = B**：引入 SwiftLint（本地跑，不入 CI）。
   - **中途补充**：用户随后确认「本地已安装 SwiftFormat」——代码风格实践据此更新为 **SwiftFormat（格式化）+ SwiftLint（静态检查）组合**，均本地运行、不入 CI；team-practices.md `## Code Style` 已按此修订。

### 参考材料到达记录

- **NemoNotch `build.sh`**（访谈 Q5 中用户粘贴的另一项目脚本，作为 Curator 打包发布的**参考模式**）：`xcodebuild archive` → 导出 `.app` → 自签证书 `codesign` → 打 DMG → 安装到 `/Applications` 并重新启动；单架构可选（arm64 / x86_64）；版本号取 git tag、build 号取 commit 数。**处理方式**：只采纳模式与步骤，未把 NemoNotch 的专有取值（证书名、app 名等）当作 Curator 的事实写入实践；原始文件不在本仓库，内容以访谈转述记录为准（本 Lead 未直接读取原文件）。

### 候选硬规则处置（discovered-rules.md 复核结论）

- `LibraryStore.scan()` 幂等性：**维持排除**——无测试钉住（CodeKB 明载 scan 的文件系统路径未测）；若后续补测可再升格。
- 「两条数据通道分离」（md 重扫永不触碰用户状态）：维持候选、未升格——架构佐证充分但测试仅侧证（收件箱用例），访谈未裁定。
- 提交信息 `type: subject` 约定：维持不立规——仅 3 个样本，证据太弱。
- 访谈六项答案均为**实践姿态**，归 team-practices.md，未新增为 ALWAYS/NEVER 规则。

## 未消除的不确定性

- **历史样本极小**：3 个提交全部产生于 2026-10-25 单日（基线 + AI-DLC 桥接），无法据此推断作者的长期开发节奏或评审习惯；Way of Working 的「历史证据」实际只有「现状是线性 main」这一点，其余依赖访谈确认与 org 默认。
- **AI 协作模式不可直接观测**：提交信息显示 AI-DLC 桥接工作，但 AI 在既有 v0.1 代码中的参与程度无从考证，仅能采信 CodeKB 的静态评估。
- **覆盖率真实数值未知**：无 xccov/门禁配置，CodeKB 明载「具体百分比未知」；80% 目标当前是否已满足无法验证，首次本地覆盖率报告（Q4 门槛）落地时才能得知。
- **TDD 姿态与存量缺口的衔接**：UI 层零测试、`scan()` 未测的现状在 TDD 姿态下如何补（是否为缺口补测试、还是仅增量 TDD）访谈未展开，留给后续阶段。
- **NemoNotch 参考模式的落地差异**：Curator 打包脚本的具体参数（证书、架构选择、DMG 命名）在落地时才能确定；参考材料未经本 Lead 直接读取原文件。
- **CodeKB 即逆向快照**：六件消耗物是对 `ea21600` 基线的逆向结论，非作者自述；访谈已对六项实践拍板，但 CodeKB 细节若有出入仍以代码为准。

## 上游覆盖（消耗的 CodeKB 产物）

`aidlc/spaces/default/codekb/Curator/`：code-structure.md、technology-stack.md、dependencies.md、code-quality-assessment.md、architecture.md、business-overview.md（另有 component-inventory.md、api-documentation.md、reverse-engineering-timestamp.md 未在本阶段最低消耗集内，需要时可查）。
