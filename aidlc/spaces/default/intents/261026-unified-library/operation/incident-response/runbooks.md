# 故障手册（Runbooks）— u-全意图

> 输入：[alarms](../observability-setup/alarms.md)（告警条件）、[dashboards](../observability-setup/dashboards.md)（观测面）、各单元 [security-design](../../construction/u1-library-core/nfr-design/security-design.md)、[infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)、[rollback-runbook](../deployment-pipeline/rollback-runbook.md)（回滚总手册，本文件为故障分类展开）。零云：无 SSM/Automation——手册即命令序列。

## 六类故障手册

### R1 迁移首启失败（P1）

症状：首启迁移报错/卡重试。诊断：重启 app 观察是否收敛（幂等，FR6.2）。处置：重试无效→按 [rollback-runbook](../deployment-pipeline/rollback-runbook.md) 条件②回滚（重装 previous DMG）；**迁移幂等保证旧版重装后重跑收敛，不删任何数据**。验证：冒烟统计迁移位+条目计数正常。

### R2 手册目录隐私权限拒（P2）

症状：分区空+诊断提示「无读取权限(系统隐私设置未放行)」（LibraryStore 诊断分支在案）。处置：系统设置→隐私与安全性→完全磁盘访问/文件与文件夹 放行 Curator。验证：重开 app 分区有内容。注意：目录不存在=正常空态（首次配置手册路径），与权限拒是不同诊断。

### R3 发布门红（P2）

症状：`./build.sh` 任一门失败。处置：看 `.build/gate-*.log` 定位；真实回归→修复→重过门（**不削弱用例**，NEVER 规则）；AX 偶发→隔离复跑确认→整体重跑（[deployment-log](../deployment-execution/deployment-log.md) 失败趟 1 在案）。

### R4 AX UI 测试偶发（P3）

症状：仅 `GalleryAccessibilityAuditTests` 红、其余全绿。诊断：失败日志见「interrupting elements」来自第三方覆盖窗（NemoNotch/crisp.app 等）。处置：隔离复跑（`-only-testing:`）→过则整体重跑；频发则发布前暂退覆盖窗应用（project.md learning 在案）。

### R5 扩展配对失效（P3）

症状：popup 状态条失败态/提交 401。诊断：app 设置页配对区状态；`GET /health` 预探。处置：设置页「重置配对」→ 重新配对（旧 token 即失效，NFR7.11 验证用例在案）；仍不通→检查 app 是否运行（CaptureServer 随 app 起停）。验证：体感④全链。

### R6 数据计数骤变（P1）

症状：冒烟统计条目/五类计数偏离注入样本。诊断：对比 `--curator-dump-stats` 输出与上一次发布记录。处置：计数少→查手册扫描诊断（R2 权限路径）；SwiftData 异常→回滚旧版验证（数据在 ~/Library 不随回滚消失）；md 事实源零风险（应用侧永不写删）。验证：复跑冒烟对齐。

## 通用红线

任何手册处置均不得：写/删 md 三本手册（NEVER）；记录 pairToken 值入日志；为变绿削弱测试。
