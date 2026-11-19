# 验证报告 — bilibili-capture（环境/供给面）

> 输入：[cd-config](../deployment-pipeline/cd-config.md)（发布流水线与门）+ environment-inventory.md（工具链实测快照）。验证口径=本机逐项实测（无云端供给可验证，「本机即唯一环境」先例）。

## 验证矩阵（2026-11-19）

| # | 项 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 工程生成 | `xcodegen generate` | ✓（三单元各自跑过，project.yml 未动 target 面） |
| 2 | 编译 | `xcodebuild build -scheme Curator` | BUILD SUCCEEDED ×3（最近 2026-11-19 14:47） |
| 3 | 测试编译 | `xcodebuild build-for-testing` | TEST BUILD SUCCEEDED（55 新用例可执行性证明） |
| 4 | 格式门 | `swiftformat --lint`（触碰文件） | 0 违规 |
| 5 | 静态检查门 | `swiftlint`（触碰文件） | 0 error、零新类别 |
| 6 | 端到端发布冒烟 | `./build.sh --skip-gates`（archive→codesign→DMG→安装→冒烟） | exit 0 ×3 |
| 7 | 真实使用冒烟 | 冒烟统计 | 「视频：1」——用户经真实入口收录一条 B 站视频成功（元数据补全+落盘端到端证据） |
| 8 | 出网面 | api.bilibili.com view API | 实测可达（收录成功即端到端证据；GET-only/无鉴权/字节上限走 C3 契约） |
| 9 | 测试执行 | 全量 XCTest/Vitest | 未执行——团队契约收口 build.sh 门 A/用户点名（如实，非缺口） |
| 10 | IaC 供给 | — | N/A（零云设施、零 IaC；以工具链实测替代，2026-11-01 learned 先例） |

## 结论

本机环境对 bilibili-capture 全部供给项**就绪**：app-target 工具链六件套版本在案、发布流水线三过、真实收录冒烟在案；唯一留待发布门的项=全量测试执行（门 A 首跑 55 新用例）。

## 遗留

无阻塞项；u3 九项眼验与 AC6.1.1 多入口抽验为发布后人工检查点（phase-check-construction.md 交接清单）。
