# CI 配置 — bilibili-capture

## 豁免声明（Affirmed Deviation）

本项目不搭建 CI（实践访谈 Q4=A，team.md `## Testing Posture`/`## Deployment` 在案）：框架默认的「合并前 CI 执行」由用户确认替换为「合并前本地执行」。`org.md` `## Deployment` 的 deploy-on-merge/staging/production 门禁不适用（无 staging/production 环境存在）；仓库无任何远端 CI/CD 配置（`.github/workflows` 不存在）——此为裁决状态而非缺口（上一意图 ci-config.md 同口径先例）。

## 替代流水线：本地双栈门（build.sh 发布前门，默认必跑）

输入：三单元 code-generation/code-summary.md（u1 收录管线 / u2 呈现层 / u3 内嵌播放器）+ build-and-test/build-and-test-summary.md + build-and-test/test-results.md。

| 门 | 命令 | 挡入标准 | 本意图状态 |
|---|---|---|---|
| C 格式 | `swiftformat --lint` + extension `npx prettier --check` | 0 违规 | 触碰文件 0 违规（三单元各自核验在案） |
| D 静态检查 | `swiftlint` + extension `npx eslint` | 0 error | 0 error、零新类别（HEAD 基线对照） |
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` | 0 失败 | 55 新用例写而在场（build-for-testing 编译过）；执行收口此门/用户点名 |
| A′ extension 构建 | extension `npm run build`（wxt+tsc） | EXIT=0 | 本意图零触碰 extension |
| A″ extension 测试 | extension `vitest --coverage` | 0 失败 | 本意图零触碰 extension（存量 49 用例发布门执行） |

## 触发与分支

- 触发：本地手动（单人 + AI 协作，无远端协作流）；分支策略=单主干 trunk-based（实践访谈 Q1=A）。本意图全部改动位于 main 工作区（未提交），按团队实践的 squash 单提交由收尾/交接承载。
- 执行证据：build-and-test/test-results.md——BUILD SUCCEEDED ×3、`./build.sh --skip-gates` exit 0 ×3（archive→打包→安装→冒烟，含用户真实收录一条 B 站视频，冒烟统计「视频：1」）。

## 工件仓库

无——发布=本地打包（build.sh archive→codesign→DMG→安装→冒烟，Operation 阶段承载）；回滚=退回上一提交重建（team.md `## Deployment`）。

## 契约目标 CI-BEFORE-MERGE 落位

scope_floor 的 CI-BEFORE-MERGE（CI 执行）按上述豁免映射为「build.sh 发布前门本地执行」：本意图已过验证线（build.sh --skip-gates exit 0 ×3，冒烟口径）；全量测试执行（门 A）为正式发布出口，非日常步骤（团队 Testing Posture 双层口径，NEVER 自行跑测试）。
