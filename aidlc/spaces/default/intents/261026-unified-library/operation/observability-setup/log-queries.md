# 日志查询（Log Queries）— u-全意图

> 输入：[monitoring-design](../../construction/u4-gallery-ui/infrastructure-design/monitoring-design.md) Logs 节（Pulse 本地日志库）、[security-design](../../construction/u7-browser-extension/nfr-design/security-design.md)（日志卫生红线）、[infrastructure-specification](../../construction/u7-browser-extension/infrastructure-design/infrastructure-specification.md)（Pulse 共享资源行）。无 CloudWatch Logs Insights——本地查询路径如下。

## 查询路径

| 需求 | 查询方式 |
|---|---|
| 运行期错误排查 | app 内 Pulse 日志查看器（u1 记录器协议；各单元错误留痕沿协议注入） |
| 发布健康快照 | `Curator.app/Contents/MacOS/Curator --curator-dump-stats --curator-autoquit`（条目/mark/五类计数/迁移位） |
| 测试失败定位 | `.build/gate-xcodebuild-test.log` + `.build/release-gates.xcresult`；扩展侧 vitest 输出 |
| 发布过程审计 | `.build/archive.log`、`.build/smoke.log`、[deployment-log](../deployment-execution/deployment-log.md) 失败趟表 |

## 保留与卫生

- 保留：Pulse 库随应用数据在 `~/Library`（无云端滚动策略；本地无强制保留期）。
- **红线（security-design 全单元在案）**：pairToken 永不入日志（401 拒绝不记 token 值）；扩展生产无 console 输出（开发期例外）；md 三本手册永不写删（NEVER 规则——日志面零触碰数据事实源）。
- 聚合：不适用（单进程留痕，无聚合管道）。
