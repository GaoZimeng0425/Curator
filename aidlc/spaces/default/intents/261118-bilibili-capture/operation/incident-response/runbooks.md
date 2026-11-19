# 事故响应 Runbook — bilibili-capture

> 输入：[dashboards](../observability-setup/dashboards.md)（Pulse 运行面板/质量面板）、[alarms](../observability-setup/alarms.md)（发布门自阻+冒烟退出码+眼验触发）。单元级 nfr-design 不存在（NFR 落各单元 nfr-requirements）。单人单机——runbook 均为「本人可执行」步骤，不虚列组织能力（project.md 2026-11-01 learned）。

## Runbook 1：B 站补全失效（API 形状变更/风控信封）

- **症状**：新收录 B 站视频缺标题/封面/UP 主/时长（回落通用收录形态）。
- **判别**：Pulse 运行面板查 MetadataFetcher 留痕；手工 `curl api.bilibili.com/x/web-interface/view?bvid=<BV>` 对照信封形状（code/data 字段）。
- **处置**：API 形状变更 → 更新 `bilibiliMetadata` 解析 + **同步增补/更新契约用例**（NEVER 削弱既有断言）→ `xcodegen generate` + build 验证 → 发布门全绿再装。API 整体不可用 → 既有回落已降级（不阻收录），择时修。

## Runbook 2：站内播放大面积不可用（播放页改版/A3 信号漂移）

- **症状**：可播 BV 条目点击后普遍转 unavailable 态或拒绝页信号误判。
- **判别**：同一链接在系统浏览器可正常播放？可 → B 站侧改版；不可 → 网络/本机面。
- **处置**：B 站侧改版 → 眼验校准 A3 信号集（httpRejected 通道，u3 构造期校准点）→ 更新 `VideoPlaybackLogic` 判定 + 用例同步；收录链不受影响（播放判定纯静态，NFR-S3），不构成数据事故。

## Runbook 3：发布版本缺陷（app 级）

- **症状**：冒烟失败/眼验九项明显不合格/日常使用崩溃。
- **处置**：按 deployment-pipeline/[rollback-runbook](../deployment-pipeline/rollback-runbook.md)——keep-last 旧 DMG 直装或退回上一提交重建；零数据损失面（文件树事实源在 /Applications 外）。

## Runbook 4：WebView 残留/内存异常

- **症状**：长时间使用内存上涨、疑似播放器实例未销毁。
- **判别**：Activity Monitor 观察 WebContent 进程数（NFR-P1 门控：至多一个、dismantle 即 stopLoading）。
- **处置**：复现路径记 Pulse + 作为 bug 走下一迭代（u3 用例已钉懒加载/销毁语义，缺陷属实现回归，修实现不削用例）。
