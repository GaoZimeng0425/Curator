# 告警（Alarms）— bilibili-capture

> 本地单机零云：无告警服务/无通知通道/无值班面（上一意图同口径先例）。

## 等价告警面

| 云告警概念 | 本机等价物 |
|---|---|
| 构建告警 | build.sh 任一门失败即 exit≠0 自阻发布（门 A 首跑抓出 2 处测试笔误即实例——deployment-log.md 失败趟在案） |
| 运行告警 | 发布冒烟 `--curator-autoquit` 非零退出 = 阻断「发布完成」 |
| 体感告警 | 眼验九项不合格 → rollback-runbook.md 触发条件（用户人工判断） |
| 出网异常 | B 站 API 失败/短链解析失败 → 代码路径内回落（fetchGeneric/原始 URL），不弹不噪 |

## 阈值口径

无量化告警阈值面（无 SLO 支撑，见 slo-config.md）；唯一硬门=发布门与冒烟退出码。
