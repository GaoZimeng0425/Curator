# 环境验证报告 — u-全意图

> 输入：[environment-inventory](environment-inventory.md)（盘点表）、各单元 [infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（本机形态口径）、[cd-config](../deployment-pipeline/cd-config.md)（发布流水线前置件）。本报告为**逐项实测**结果（命令真跑，非纸面核对），验证本机环境满足 build.sh 全流程前置件。

## 验证矩阵（实测 2026-11-01）

| # | 验证项 | 命令 | 实测结果 | 判定 |
|---|---|---|---|---|
| V1 | 主机/架构 | `sw_vers -productVersion` / `uname -m` | 27.0.1 / arm64（单架构默认 arm64，cd-config 在案） | PASS |
| V2 | Xcode | `xcodebuild -version` | Xcode 27.2 (Build 27B52) | PASS |
| V3 | 工程生成器 | `xcodegen --version` | 2.46.0（project.yml→pbxproj 通道在位，ALWAYS 规则前置件） | PASS |
| V4 | 格式化 | `swiftformat --version` | 0.64.4（双栈门 A″ 工具） | PASS |
| V5 | 静态检查 | `swiftlint version` | 0.65.1（双栈门 B 工具，0 error 口径） | PASS |
| V6 | 扩展栈 | `node --version` / `pnpm --version` | v24.22.1 / 12.16.1（extension/ 构建+48 vitest 前置件） | PASS |
| V7 | 签名身份 | `security find-identity -v -p codesigning` | `octok-dev` 有效（7809A549…4E79）；共 3 identities | PASS |
| V8 | 版本源 | `git rev-list --count HEAD` / `git tag` | 3 commits / **0 tags** → build.sh 无 tag 回退路径**必须**（回退 project.yml `0.1.0`，build=3） | PASS（带约束） |
| V9 | 数据目录 | `ls ~/Library/Application Support/Curator/` | `images/` 存在（数据位在 /Applications 外，recreate 安全） | PASS |
| V10 | 扩展产物 | `ls extension/.output` | `chrome-mv3/` 已构建 | PASS |
| V11 | 回环端口面 | 源码核验 `CaptureServer.swift` `bind(port:)` | `port==0` 走 `.any` 系统随机 + ChannelDirectoryStore 落盘——无固定端口预留/冲突面 | PASS |
| V12 | 安装位 | `ls -d /Applications/Curator.app` | 不存在（首装属 Deployment Execution，非本阶段缺陷） | N/A（预期） |

## 结论

- **12/12 判定通过**（V12 为预期性 N/A）；本机环境满足 cd-config 发布流水线（①archive→⑤安装）全部前置件。
- 唯一约束进 build.sh：**无 tag 回退**（V8）——版本号取 `git tag` 最后一个，为空时回退 project.yml 的 `0.1.0`，build 号恒取 commit 数。该约束已在 [environment-inventory](environment-inventory.md) 版本源行登记，Deployment Execution 落地脚本时实现。
- 遗留到 Deployment Execution 的动作（非本阶段缺口）：/Applications 首装、签名拨回（CODE_SIGNING_ALLOWED=NO → 真签名，cd-config ③ 在案）。
