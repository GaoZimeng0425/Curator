# 健康检查报告 — u-全意图

> 输入：[deployment-log](deployment-log.md)（成功趟全记录）、[cd-config](../deployment-pipeline/cd-config.md)（流水线定义）、[deployment-strategy](../deployment-pipeline/deployment-strategy.md)（recreate 策略）、[environment-inventory](../environment-provisioning/environment-inventory.md)（环境基线）。安装后逐项核验，2026-11-01 14:07 后实测。

## 检查矩阵（实测）

| # | 检查项 | 命令 | 实测 | 判定 |
|---|---|---|---|---|
| H1 | 签名完整性 | `codesign --verify --deep --strict --verbose=1` | `valid on disk` + `satisfies its Designated Requirement` | PASS |
| H2 | 签名身份 | `codesign -dv` | `Identifier=dev.curator.Curator`、Authority=octok-dev（自签，TeamIdentifier=not set 为自签预期形态） | PASS |
| H3 | App Group entitlement 落位 | `codesign -d --entitlements - --xml`（主 app + .appex 双验） | 两侧均含 `group.dev.curator.channels`（channel.json 跨进程共享容器前提，T5） | PASS |
| H4 | 版本双键 | `plutil -extract … raw` | CFBundleShortVersionString=`0.1.0`、CFBundleVersion=`3`（=commit 数） | PASS |
| H5 | 安装位 | `ls -d /Applications/Curator.app` | 在位（recreate 替换完成，首装达成） | PASS |
| H6 | 嵌入扩展 | `Contents/PlugIns/ShareExtension.appex` | 在位且独立签名（H3 双验之一） | PASS |
| H7 | DMG 产物 | `ls -lh .build/Curator-0.1.0.dmg` | 3.3M 在位（回滚介质；下次发布滚动 keep-last） | PASS |
| H8 | 启动自检 | 冒烟通道（详 [smoke-test-results](smoke-test-results.md)） | 退出码 0+统计输出 | PASS |
| H9 | 数据位隔离 | 安装路径 vs 数据路径 | 应用在 /Applications、数据在 `~/Library`（recreate 替换不触数据，deployment-strategy 口径） | PASS |

## 结论

**9/9 PASS**。Curator 0.1.0 (build 3) 已完成首装：签名链完整（含 App Group 双侧 entitlement）、版本号注入正确、扩展嵌入在位、冒烟健康。观察期遗留：五项体感验收由本人随时进行（应用已可从 /Applications 或启动台打开）；AX audit UI 测试的第三方覆盖窗偶发（deployment-log 失败趟 1）不影响产品，重跑即过，后续如频发可在发布前暂退 NemoNotch 类覆盖窗应用。
