# 健康检查报告 — bilibili-capture

> 单机本地应用无服务健康面（无探针/无指标面——「本机即唯一环境」口径，不发明不存在的监控）。

## 发布后健康判定

| 项 | 口径 | 结果 |
|---|---|---|
| 进程健康 | 发布脚本安装后重启正式实例 | ✓（build 34 运行中） |
| 冒烟自检 | --curator-dump-stats --curator-autoquit 退出码 | 0 ✓ |
| 数据层 | 资料库文件树在 /Applications 外，发布零触碰 | ✓（零 schema/零 id 派生变更） |
| 出网面 | bilibili view API（收录即验证） | ✓（真实收录在案） |
| 回滚就绪 | keep-last 旧 DMG 在位 + rollback-runbook.md | ✓ |
| MCP 转发 | 安装脚本结束旧进程不误杀 --mcp 转发 | ✓（build.sh 既有语义） |

## 遗留观察（人工）

眼验九项（smoke-test-results.md）若有不合格面 → rollback-runbook.md 触发条件与步骤在案。
