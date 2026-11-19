# 部署策略 — bilibili-capture

## 策略：本地直接安装（recreate）

- 单机单人应用：新版 DMG 安装即完全替换旧版（无并行版本、无流量切分——blue/green/canary/rolling 均不适用；上一意图同口径）。
- 触发：本人运行 `./build.sh`（发布即审批，单人=审批人）。
- 发布前门：本地双栈门默认必跑（见 quality-gates.md；门 C/D/A/A′/A″）——本意图 55 新用例在门 A 首次全量执行。

## 数据安全（本意图增量评估）

- 本意图**零 schema 迁移、零 id 派生变更**：URLNormalizer 与存量 id 零触碰（FR3.3/AC3.1.3，source-manifest 可证）——已收录条目 id/判重连续性不受发布影响。
- 新增落盘字段（author/duration/canonicalURL/coverURL，FrontmatterCodec 增量键）写入资料库文件树，**在 /Applications 之外**——替换 .app 不触碰数据；旧条目缺新键读为 nil（testMissingKeysToleratedForOptionalsAndRejectedForRequired 在案），新版对存量库只读兼容。

## 安装后冒烟

1. 启动自检：`--curator-dump-stats --curator-autoquit` 退出码 0（本意图冒烟口径已 ×3 通过）。
2. 本意图专项眼验：收录一条 B 站视频（用户已真实做过——元数据补全/时长角标/meta 行）+ u3 九项眼验清单（站内播放/Esc 停播/导航拦截/超时回退/拒绝页 A3 信号校准/浅色可读性，u3 code-summary.md）。
3. AC6.1.1 多入口抽验（发布后人工检查点，四界面入口+MCP 各收一条）。

## 前置条件

- octok-dev 自签证书可用（既有管线在案）；Xcode 27 App Group entitlement 的 profile 阻挡按 project.yml 注释口径走无签名编译+自签路径（既有处理，本意图未触碰）。
