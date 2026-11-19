# Observability Setup 问题 — bilibili-capture

> 输入：本意图三单元无 nfr-design/infrastructure-design 目录（NFR 落 nfr-requirements；零新增基础设施）。本地单机零云——全部云观测概念映射为本地等价物或 N/A（上一意图同口径先例），**零开放问题**。

## 问题清单

零开放问题——面板/告警/SLO/日志/追踪/异常检测六面全部有既有承载物或如实 N/A 声明（见同目录六文件）。

## 云观测概念映射

- **Dashboards**：本地等价四面（质量 xcresult/健康 dump-stats/运行 Pulse/体感眼验清单）。
- **Alarms**：无告警服务——等价物=发布门自阻 + 冒烟退出码 + 眼验→回滚触发。
- **SLO**：无 SLA——仅眼验目标值（播放 <3s）与冒烟退出码。
- **日志**：Pulse app 内查看器 + Console.app 备查，无聚合管道。
- **追踪**：类型级阶段信号（MetadataFetchError/NavigationOutcome），无运行时框架。
- **异常检测**：契约套件 + 发布门 + 人验三层，无指标面。
