# 实践发现访谈 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。背景：发布工程师已从 git 历史（3 个提交、线性 main）、代码知识库与工程配置中起草了实践草稿，以下是需要你拍板的团队意图。

## Q1. [开发] 分支与合并怎么走？

背景：git 历史显示单分支线性 main（无合并提交）。

A. 保持单主干 main——每个功能块 squash 合并为一个提交（草稿建议）
B. 功能分支 + 普通合并（保留分支历史）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：保持单主干 main——每个功能块 squash 合并为一个提交）

## Q2. [开发] 先建一条"贯穿始终的薄切片"吗？

说明：薄切片（walking skeleton）指一个能从头到尾跑通的最小版本——先做它来证明各部分能连起来，再往里填真正的功能。对 Curator 来说大概就是"收录一条 → 存下来 → 画廊里看到"这条最小链路。feature 流程默认开启此项。

A. 要——第一个交付单元就做成可运行的端到端薄片（草稿建议）
B. 不要——按常规顺序做，不单独做薄片
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：要——第一个交付单元就做成可运行的端到端薄片）

## Q3. [开发] 测试怎么做？

背景：现有代码是"实现和测试一起落地、测试钉住契约"的风格（非先写测试）。框架对 feature 流程另有 80% 行覆盖率与合并前跑 CI 的默认要求，而仓库目前没有 CI 和覆盖率工具。

A. test-after——先实现随后补测试，延续现状；覆盖率/CI 见 Q4
B. TDD——新功能先写测试再实现
C. 混合——核心逻辑 TDD，界面 test-after（记为 custom）
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-27，Guide me 模式：TDD——新功能先写测试再实现）

## Q4. [开发] 质量门槛怎么落地？

背景：这是草稿标注的最大决策点——框架默认要求（CI + 80% 覆盖率）与仓库现实（无 CI 无覆盖率工具）不一致。

A. 本地门槛替代——不搭 CI，每个功能块合并前在本地跑全部测试并报告覆盖率（对单人项目务实）
B. 搭 GitHub Actions CI——推送即跑测试 + 80% 行覆盖率门槛
C. 降低标准——现有测试套件保持绿色即可，不新增覆盖率要求
D. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：本地门槛——不搭 CI，每个功能块合并前在本地跑全部测试并报告覆盖率）

## Q5. [开发] 部署怎么算？

背景：本地 macOS 应用，无部署目标。

A. 确认不适用——"发布"= 本地 xcodebuild 构建，无流水线
B. 其实想要打包发布流程（如导出 .app/DMG）
C. 尚未明确
X. Other (please specify)

[Answer]: X（2026-10-27，Guide me 模式：本地构建 + 打包发布流程。用户粘贴了另一项目 NemoNotch 的 build.sh 作为参考实现：xcodebuild archive → 导出 .app → 自签证书 codesign → 打 DMG → 安装到 /Applications 并重新启动。脚本全文由主持者存档于访谈记录，实践落定为"参照该模式为 Curator 建本地打包脚本"）

## Q6. [开发] 代码风格怎么管？

背景：仓库无 linter/formatter 配置，代码遵循 Swift 习惯用法。

A. 现状延续——不引入工具，靠 Swift 习惯用法约束
B. 引入 SwiftLint（本地跑，不入 CI）
C. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-27，Guide me 模式：引入 SwiftLint——本地跑，不入 CI；用户随后补充：本地已有 SwiftFormat，格式化用 SwiftFormat、静态检查用 SwiftLint）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
