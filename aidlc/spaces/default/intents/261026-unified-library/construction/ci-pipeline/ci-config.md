# CI 配置 — u-全意图

## 豁免声明（Affirmed Deviation）

**本项目不搭建 CI**（访谈 Q4=A，team.md `## Testing Posture` 在案）：框架默认的「合并前 CI 执行」由用户确认替换为「合并前本地执行」。`org.md` `## Deployment` 的 deploy-on-merge/staging/production 门禁不适用（无 staging/production 环境）。仓库无任何 CI 配置（`.github/workflows` 不存在）——此为裁决状态而非缺口。

## 替代流水线：本地双栈门（每个 Bolt squash 合入 `main` 前必过）

| 门 | 命令 | 挡入标准 |
|---|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` | 0 失败 |
| A′ extension 构建 | `cd extension && npm run build`（wxt+tsc） | EXIT=0 |
| A″ extension 测试 | `cd extension && npm test -- --coverage` | 0 失败 |
| B 覆盖率 | xccov + vitest coverage | 单元新增文件 ≥80%（build-and-test 口径 A 裁决在案） |
| C 格式 | `swiftformat --lint .` + `cd extension && npx prettier --check .` | 0 违规 |
| D 静态检查 | `swiftlint` + `cd extension && npx eslint .` | 0 error |

## 触发与分支

- 触发：本地手动（solo 单人 + AI 协作，无远端协作流）；分支策略=trunk-based，每 Bolt `bolt-<id8>_<slug>` squash 一提交入 `main`（Q1=A）。
- 执行证据：各单元 code-summary + build-and-test/test-results.md（本轮全绿在案）。

## 工件仓库

无——发布=本地打包（`xcodebuild archive`→`.app`→codesign→DMG，Operation 阶段承载）；回滚=退回上一提交重建。
