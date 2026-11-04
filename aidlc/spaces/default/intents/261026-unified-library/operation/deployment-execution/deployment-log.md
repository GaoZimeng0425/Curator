# 部署执行日志 — u-全意图

> 输入：[cd-config](../deployment-pipeline/cd-config.md)（流水线五步）、[deployment-strategy](../deployment-pipeline/deployment-strategy.md)（recreate+冒烟口径）、[environment-inventory](../environment-provisioning/environment-inventory.md)（前置件就绪）、[test-results](../../construction/build-and-test/test-results.md)（收官基线）。执行体=仓库根 `build.sh`（本阶段落地）；以下为**真实运行记录**（第 4 趟全绿，2026-11-01 14:00–14:07）。

## 执行记录（成功趟）

| 步骤 | 时间 | 命令/动作 | 结果 |
|---|---|---|---|
| 版本取值 | 14:00 | git tag 空 → 回退 `0.1.0`；build=`git rev-list --count HEAD`=3 | 0.1.0 (build 3) @ 4cd7d73 |
| 门 C 格式 | 14:00 | `swiftformat --lint .` + `npx prettier --check .` | 0 违规 ✓ |
| 门 D 静态检查 | 14:00 | `swiftlint lint` + `npx eslint .` | 0 error ✓ |
| 门 A 全量测试 | 14:00–14:05 | `xcodebuild test -enableCodeCoverage YES`（xcresult: `.build/release-gates.xcresult`） | **238/238**（CuratorTests 233 + CuratorUITests 5，两 bundle 均 passed）✓ |
| 门 A′/A″ extension | 14:05 | `npm run build`（wxt+tsc）+ `npm test -- --coverage`（vitest 48） | 全绿 ✓ |
| ① archive | 14:05–14:07 | `xcodebuild archive -configuration Release -destination 'generic/platform=macOS'` + `MARKETING_VERSION=0.1.0 CURRENT_PROJECT_VERSION=3` + `CODE_SIGNING_ALLOWED=NO`（project.yml 在案形态） | `.build/Curator.xcarchive` ✓ |
| ② 导出 .app | 14:07 | 自 xcarchive `Products/Applications/` cp + plutil 写入版本双键 | `.build/export/Curator.app` ✓ |
| ③ codesign 真签名 | 14:07 | `codesign --force --sign octok-dev --entitlements …` 先 `.appex` 后主 app；`--verify --deep --strict` | valid on disk + satisfies Designated Requirement ✓ |
| ④ DMG | 14:07 | `hdiutil create -format UDZO`（keep-last 轮换） | `.build/Curator-0.1.0.dmg`（3.3M）✓ |
| ⑤ 安装 | 14:07 | `killall Curator` → `rm -rf /Applications/Curator.app` → cp（recreate） | `/Applications/Curator.app` v0.1.0 (build 3) ✓ |
| 冒烟 | 14:07 | `--curator-dump-stats --curator-autoquit` | 退出码 0 + 统计输出 ✓（详 [smoke-test-results](smoke-test-results.md)） |

## 失败趟与修复（全记录，审计留痕）

| 趟 | 失败点 | 根因 | 处置 |
|---|---|---|---|
| 1（13:32） | 门 A：`GalleryAccessibilityAuditTests.testDesignGalleryAccessibilityAudit` 失败（126 行「选区操作条未出现」，98.6s） | **环境偶发**：第三方覆盖窗（NemoNotch 双 Dialog、crisp.app 气泡、Browser 全屏窗）拦截 XCUITest 事件合成，中断监控耗 ~25s——与 B&T「AX 偶发」历史同源（test-results.md 在案） | 隔离复跑同用例 **PASSED**（57.5s，`.build/ax-retry.xcresult`）；未跳过未放宽（NEVER 规则），整体重跑取干净全绿 |
| 2（13:46） | 门 A 启动即败：`Existing file at -resultBundlePath` | 脚本 bug：xcresult 不自动覆盖 | `rm -rf` 后重跑（修复入 build.sh） |
| 3（13:48） | ② 导出后：`IDENTITY: unbound variable` | 脚本 bug：`$IDENTITY` 后紧跟全角括号`）`，bash 把多字节序列吸进变量名 | 改 `${IDENTITY}`（修复入 build.sh） |

## 遗留与交接

- 五项体感验收（帧率×2/⌘⇧C 面板/extension 全链/真实旧库迁移）——**安装已完成，待本人验**（build-and-test 门交接裁定；迁移冒烟位 `迁移完成:false` = 本机无旧库可迁，真实迁移验收需真实旧库）。
- keep-last：本趟无历史 DMG 可保留；下次发布起 `Curator.previous.dmg` 自动滚动。
