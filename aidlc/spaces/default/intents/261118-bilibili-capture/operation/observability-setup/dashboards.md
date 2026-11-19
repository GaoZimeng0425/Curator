# 呈报面（Dashboards）— bilibili-capture

> 输入：本意图三单元无 nfr-design/infrastructure-design 目录（NFR 内容落各单元 nfr-requirements 与功能设计；feature 面零新增基础设施）——按阶段规则「只对存在的证据设计」。本地单机零云：无 CloudWatch 面板，本文件定义本地等价「面板」（上一意图同口径）。

## 面板清单（本地等价物）

| 面板 | 承载物 | 查看方式 |
|---|---|---|
| 质量面板 | `.build/release-gates.xcresult`（308 用例，含 B 站 55 新例）+ vitest 输出 | 每次发布跑 build.sh 自动产出（build 34 已留档） |
| 健康面板 | 冒烟统计（`--curator-dump-stats`：条目/视频计数、收录位） | 发布时自动；平时可手动跑 |
| 运行面板 | Pulse 应用内日志查看器（既有错误留痕面，零网络） | app 内直接查；B 站收录失败回落通用路径沿既有 MetadataFetcher 留痕面，不新增通道 |
| 体感面板 | u3 九项眼验清单 + AC6.1.1 多入口抽验 | 发布后人工（smoke-test-results.md） |

## 布局说明

单人单机：无团队共享仪表盘需求；上述四面即全部呈报面——不发明额外面（发明即过度设计）。
