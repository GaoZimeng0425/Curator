# 发布日志 — bilibili-capture（Deployment Execution）

> 输入：[cd-config](../deployment-pipeline/cd-config.md)、[deployment-strategy](../deployment-pipeline/deployment-strategy.md)、[environment-inventory](../environment-provisioning/environment-inventory.md)、[build-test-results](../../construction/build-and-test/test-results.md)。用户拍板「现在正式发布」（2026-11-19，deployment-execution-questions.md Q1）。

## 版本与提交

- **Curator 0.1.0 (build 34) @ 5f8dfe5**，DMG=`.build/Curator-0.1.0.dmg`（keep-last 轮换在位，回滚件就绪）。
- 提交序列：`b2f8189` feat(capture) 功能主体（20 文件 +2014）→ `d2258c8` chore(aidlc) 审计流水（159 文件）→ `5f8dfe5` fix(tests) 门 A 首跑两处常量笔误。

## 发布时间线（最终成功趟，19:04:59–19:07:22）

| 步骤 | 结果 |
|---|---|
| 门 C 格式（swiftformat --lint + prettier） | ✓ |
| 门 D 静态检查（swiftlint + eslint） | ✓ |
| 门 A 全量测试（xcodebuild test，xcresult 留档 `.build/release-gates.xcresult`） | **308 用例 0 失败**（含本意图 55 新例首次全量执行） |
| 门 A′/A″ extension（wxt+tsc / vitest） | ✓（本意图零触碰，存量 49 例绿） |
| ① archive（Release）→ ② 导出 .app → ③ codesign（octok-dev） | ✓ |
| ④ DMG（keep-last）→ ⑤ 安装 /Applications（recreate） | ✓ |
| 冒烟自检（--curator-dump-stats --curator-autoquit） | exit 0 → **发布完成 ✓** |

## 失败趟记录（如实，两趟）

1. **19:56 第一趟**：门 C `npx: command not found`——本会话沙盒 shell 不含 fnm 管的 node（用户 node 经 fnm，`.zshrc` 有 `fnm env` eval；沙盒不继承）。处置：`eval "$(fnm env)"` 前置后重跑，非产品缺陷。
2. **19:01 第二趟**：门 A 首跑 308 例中 2 失败——均为**测试常量笔误**（非实现缺陷）：`testDurationLabelFormatsMMSS` 写 5999 期望 "99:59"（5999 秒实为 1:39:59，超一小时与兄弟用例 3671→"1:01:11" 自相矛盾；改 3599→"59:59" 边界钉桩）；`testCodeZeroMapsAllFiveFields` 期望值多一空格与 fixture 不符（改期望对齐）。处置：修常量、断言强度不削（NEVER 规则口径——契约点不变），commit `5f8dfe5` 后重跑。

## 结论

正式发布完成；第三趟全门全绿，build 34 已安装重启。眼验九项清单待用户（u3 code-summary.md）。
