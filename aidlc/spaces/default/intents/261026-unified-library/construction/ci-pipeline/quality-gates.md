# 质量门定义 — u-全意图

## 合并前（本地执行，等同 CI 门）

1. **全量测试门**：Swift 全量（本意图收官基线 238）+ extension 48 全绿；既有用例零削弱（NEVER 规则）。
2. **覆盖率门**：单元新增文件行覆盖 ≥80%（口径 A 人门裁决 2026-10-31 在案；全 target 71.13% 记为已知缺口——存量 Views 零测试）。
3. **格式门**：swiftformat 0 违规 + prettier 全过。
4. **静态检查门**：swiftlint 0 error + eslint 0 error（extension 含 no-console=error 日志卫生）。
5. **类型门**（extension）：`npm run build` 含 `tsc --noEmit`，类型错误挡入。

## 追溯门（合并在案证据）

- 每 Bolt：source-manifest.json + traceability.json（engine 验证）。
- 阶段收口：跨单元追溯门 pass（31 FR+7 NFR+52 AC，cross-unit-traceability.md）。

## 发布前（Operation 阶段）

- 本地打包冒烟：构建→安装→启动自检（`--curator-dump-stats --curator-autoquit` 冒烟通道在案）。
- 五项体感验收（build-and-test 门裁决：Operation 打包安装后一并人验——帧率×2/面板唤起/extension 全链/真实迁移）。
