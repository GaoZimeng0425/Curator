# Deployment Execution 问题 — u-全意图

> 输入：[cd-config](../deployment-pipeline/cd-config.md)（发布流水线五步）、[deployment-strategy](../deployment-pipeline/deployment-strategy.md)（recreate+冒烟）、[environment-inventory](../environment-provisioning/environment-inventory.md)（本机环境实测就绪）、[test-results](../../construction/build-and-test/test-results.md)（收官基线 238+48 全绿）。非 AWS 部署——`aws sts get-caller-identity` 前置检查不适用（零云面）。

## 问题清单

（零开放问题——四项前置检查模板全部已有裁决或本次实测覆盖）

- 部署前置检查是否全过？→ build.sh 内置发布前门：本地双栈门（Swift 全量+extension vitest+swiftformat/swiftlint+eslint/prettier/tsc）**真跑**复检（quality-gates 发布前节在案）。
- 数据库迁移是否需要且已测？→ SwiftData 首启迁移（u6）幂等可重试、单测在案；真实旧库验收=体感⑤，安装后由本人验（build-and-test 门交接裁定）。
- 依赖服务是否可用健康？→ 零外部服务（各单元 infrastructure-specification）；CaptureServer 按需回环启动，无预置依赖。
- 部署窗口？→ 即时（单人=生产审批人，deployment-strategy 触发条件=本人运行 `./build.sh`）。

## Consolidated Summary Confirmation

- **执行内容**：落地仓库根 `build.sh` 并真跑一次完整发布——发布前门（双栈复检）→ ①archive（无签名，沿 project.yml CODE_SIGNING_ALLOWED=NO）→ ②自 xcarchive Products 导出 .app（版本=无 tag 回退 `0.1.0`、build=commit 数，经 MARKETING_VERSION/CURRENT_PROJECT_VERSION 注入）→ ③codesign 拨回真签名（octok-dev 手签 .appex→主 app，各带自身 entitlements；App Group 手签不需要 profile——绕开 Xcode 27 构建期阻点）→ ④hdiutil DMG（keep-last 轮换保留上一版）→ ⑤安装 /Applications（recreate：先删旧 .app）
- **安装后验证**：启动自检冒烟 `/Applications/Curator.app/Contents/MacOS/Curator --curator-dump-stats --curator-autoquit`（退出码 0+统计输出=健康）+ `codesign --verify --deep --strict` + 进程级健康检查（启动→存活→自动退出）
- **数据安全**：安装不触碰 `~/Library` 数据（deployment-strategy）；原始 md 三本手册永不写删（NEVER 规则）
- **产物落档**：deployment-log（全流水线真实命令输出）、smoke-test-results（冒烟输出+退出码）、health-check-report（签名校验/版本核对/安装位状态）；数据库迁移日志不适用（无外部 DB，SwiftData 迁移即首启行为）
- **版本裁决（env-provisioning 遗留开放问题）**：本次不打 tag——版本取回退值 0.1.0（build 3）；正式打 tag 时机留给本人后续决定，build.sh 逻辑两者兼容

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
