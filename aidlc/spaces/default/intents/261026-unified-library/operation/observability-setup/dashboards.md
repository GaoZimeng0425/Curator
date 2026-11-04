# 呈报面（Dashboards）— u-全意图

> 输入：各单元 [monitoring-design](../../construction/u4-gallery-ui/infrastructure-design/monitoring-design.md)（u4/u5/u7 同口径：呈报面=体感清单+日志查看器）、[performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md)、[infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)。本地单机零云——无 CloudWatch 面板；本文件定义本地等价「面板」。

## 面板清单（本地等价物）

| 面板 | 承载物 | 查看方式 |
|---|---|---|
| 质量面板 | `.build/release-gates.xcresult`（Swift 238）+ vitest 输出 | 每次发布跑 build.sh 自动产出 |
| 运行面板 | Pulse 应用内日志查看器（u1 记录器协议） | app 内直接查（不用 Console.app） |
| 健康面板 | 冒烟统计（`--curator-dump-stats`：条目/mark 计数、迁移位） | 发布时自动；平时可手动跑 |
| 体感面板 | 五项体感验收清单（帧率×2/⌘⇧C/extension 全链/真实迁移） | build-and-test 门交接，安装后人验 |

## 布局说明

单人单机：无团队共享仪表盘需求；上述四面即全部呈报面，与各单元 monitoring-design「Dashboard 不适用（本地）」声明一致——不发明额外面。
