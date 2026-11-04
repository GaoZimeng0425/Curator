# 漂移报告 — u-全意图

> 输入：[deployment-log](../deployment-execution/deployment-log.md)、[environment-inventory](../environment-provisioning/environment-inventory.md)（基线）、[slo-config](../observability-setup/slo-config.md)。零云=无 AWS Config 面；本机漂移面如下，复检时点=每次发布（build.sh 前置门）。

## 漂移面盘点

| 漂移面 | 基线（2026-11-01） | 漂移风险 | 复检通道 |
|---|---|---|---|
| 工具链版本 | Xcode 27.2 / xcodegen 2.46.0 / SwiftFormat 0.64.4 / SwiftLint 0.65.1 / node 24 / pnpm（npm 锁） | Xcode/工具大版本升级 → 构建/门行为变化 | 每次发布门 A/C/D 自然暴露（版本不兼容即门红） |
| 构建配置 | project.yml 唯一事实源（pbxproj/xcscheme=生成物） | 手改生成物会被覆盖（NEVER 规则在案） | ALWAYS 规则（改 yml 后 xcodegen） |
| 已装应用 | /Applications v0.1.0 (build 3) = git 4cd7d73 | 源码前进未重发布 → 装机落后 | build.sh ⑤ recreate 每次==当前提交；版本双键可查 |
| 扩展产物 | extension/.output/chrome-mv3（已构建） | 源码改后未重 build → 浏览器侧旧版 | 门 A′ 每次重 build（同一产物） |
| 签名身份 | octok-dev 有效 | 证书过期/删除 → ③ codesign 失败 | 每次发布 step ③ 即时暴露 |

## 结论

首发日零漂移（基线==装机==源码同提交）。单机形态下漂移检测由「发布门时点复检」承载，无持续检测面（与 [slo-config](../observability-setup/slo-config.md) 发布时点测量口径一致）。
