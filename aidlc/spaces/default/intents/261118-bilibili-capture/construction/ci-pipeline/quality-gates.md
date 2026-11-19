# 质量门定义 — bilibili-capture

## 合并前（本地执行，等同 CI 门；依据 build-and-test-summary 与 test-results）

1. **编译门**：`xcodegen generate` + `xcodebuild build` BUILD SUCCEEDED——本意图 ×3 在案（最近 2026-11-19 14:47）。
2. **格式门**：swiftformat --lint 0 违规（触碰文件，三单元在案）。
3. **静态检查门**：swiftlint 0 error、零新 warning 类别（HEAD 基线对照在案）。
4. **契约用例门**：改行为必改/增测试——55 新用例与实现同批交付、build-for-testing 编译过（写而不跑，custom Testing Posture；执行收口发布门或用户点名，NEVER 自行执行）。
5. **追溯门**：三单元 code-generation/traceability.json + 跨单元追溯——`aidlc engine sensor-traceability --stage build-and-test` **pass:true, uncovered:[]**（23 FR + 6 NFR + 33 AC 全覆盖；AC3.1.4 为用户裁定的已接受 N/A）。

## 发布前（build.sh 发布门，Operation 承载）

- 门 C / D / A / A′ / A″（命令与挡入标准见 ci-config.md 流水线表）；门 A 是本意图 55 新例的首次全量执行出口（xcresult 留档人工查看，80% 行覆盖率为目标值、无阈值门——团队口径）。
- 打包冒烟：`--curator-dump-stats --curator-autoquit` 退出码 0 为过——本意图 `--skip-gates` 冒烟口径已 ×3 通过（含用户真实收录一条 B 站视频）。

## 人工检查点（不阻塞门，交接清单）

- u3 九项眼验（u3 code-summary.md：站内播放/Esc 停播/导航拦截/超时回退/拒绝页 A3 信号校准/浅色模式可读性等）。
- AC6.1.1 多入口抽验（四界面入口+MCP 各收一条抽验，发布后人工检查点）。
- av 形态不可播偏差告知（C2 回签 2026-11-19 在案，最终交接重述）。
