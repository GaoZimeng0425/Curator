<!-- INVARIANT: examples are single-line HTML comments so a fresh template parses to total=0 (MEMORY_EMPTY). Do NOT un-comment or split across lines. t100 guards this. -->
> This file is kept up to date automatically while the stage runs. Add observations at the review step, not by editing here directly.

## Interpretations
<!-- example: 2026-05-29T10:14:32Z — chose REST over GraphQL; the consuming team only needs CRUD, revisit if subscriptions land -->
- 2026-11-01T04:41:43Z — CONDITIONAL 阶段按「本机即唯一环境」解读执行；AWS 模板四问映射为不适用项，产物落为本机盘点+逐项实测（12 项验证矩阵），与 deployment-pipeline 的零开放问题模式一致。

## Deviations
<!-- example: 2026-05-29T10:14:32Z — skipped the optional caching layer the stage prose suggested; the dataset is small enough that it adds risk -->
- 2026-11-01T04:41:43Z — 跳过 Step 3「Provision target AWS environments using IaC」——零云设施无 IaC 可跑（三份 infrastructure-specification 同口径 IaC=不适用），以工具链实测命令替代供给验证。

## Tradeoffs
<!-- example: 2026-05-29T10:14:32Z — picked TDD over BDD this run; the team is unit-first and the domain is well-understood -->
- 2026-11-01T04:41:43Z — 盘点为一次性实测快照（非漂移检测）——无云端可漂移，本机环境漂移面=工具链升级，留待 build.sh 每次发布时前置门自然复检。

## Open questions
<!-- example: 2026-05-29T10:14:32Z — confirm the retention window with compliance before the next stage hardens the schema -->
- 2026-11-01T04:41:43Z — git 0 tags 下 build.sh 版本回退取 project.yml 0.1.0——是否在首次正式发布时打 v0.1.0 tag，由 Deployment Execution 时人定。
