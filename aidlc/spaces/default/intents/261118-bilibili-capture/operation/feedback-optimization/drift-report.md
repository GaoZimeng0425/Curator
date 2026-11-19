# 漂移报告 — bilibili-capture

> 输入：[dashboards](../observability-setup/dashboards.md)（质量面板）、[alarms](../observability-setup/alarms.md)（发布门自阻）。单机单快照口径——本报告为发布时点漂移面盘点，非持续检测（environment-inventory 漂移口径延续）。

## 漂移面盘点

| 漂移面 | 现状 | 复检机制 |
|---|---|---|
| 本机工具链 | 六件套版本在案（2026-11-19 快照） | build.sh 每次发布前置门自然复检 |
| 行为漂移（代码） | 308 用例契约钉住 | 门 A 拦截——实例：首跑即抓出 2 处测试常量笔误（deployment-log.md 失败趟） |
| 外部依赖（B 站 API/播放页） | 当前实测可达、真实收录在案 | 无主动探测——用户使用中感知 → incident-response Runbook 1/2 承接 |
| 数据面 | 文件树事实源，零 schema 变更 | 无迁移漂移面（增量 frontmatter 键） |

## 结论

无自动化漂移检测（如实）；三层复检（发布门/契约套件/人验）与既有声明一致。
