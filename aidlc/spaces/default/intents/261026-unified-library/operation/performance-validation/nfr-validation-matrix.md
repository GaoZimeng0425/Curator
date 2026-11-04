# NFR 验证矩阵 — u-全意图

> 输入：[test-results](test-results.md)（今日实测+人验状态）、各单元 [performance-requirements](../../construction/u5-design-gallery/nfr-requirements/performance-requirements.md)、[performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md)、[dashboards](../observability-setup/dashboards.md)。目标 vs 实际逐条对账；达标证据=断言通过（预算内）或人验。

## 性能类 NFR 矩阵

| NFR | 目标 | 自动层实际 | 手动层 | 状态 |
|---|---|---|---|---|
| NFR1.2 搜索就绪 | <200ms 千条 | 28ms（断言过） | — | **达标** |
| NFR2.1 面板唤起 | <300ms | 205ms（断言过） | ③使用中验 | 自动达标 |
| NFR2.2 提交流程 | ≤C2 上界 | 进行中态断言过 | ③含提交流 | 自动达标 |
| NFR2.4 popup 即时 | <300ms | 初始态零异歀断言过 | ④使用中验 | 自动达标 |
| NFR3.2 网格滚动 | 60fps | —（无头测不了） | ①使用中验 | **使用中验** |
| NFR3.3 切换派生 | <100ms | 24ms（断言过） | — | **达标** |
| NFR3.5 瀑布流滚动 | 60fps | 分列纯函数计时过（辅助层） | ②使用中验 | 辅助达标/主体使用中验 |
| NFR3.6 提取 guard | 3s 双臂 | fake timers 过 | ④使用中验 | 自动达标 |

## 非性能类 NFR（本阶段核对范围外，证据在案）

NFR4.x 迁移（幂等单测+B&T 在案，⑤真实场景待人验）；NFR5.x 呈现降级（三态断言过）；NFR6.x 可用性（AX audit 自动层今日 5/5 过；VoiceOver 人工走查随④）；NFR7.x 本地性/安全（零出网断言+pairToken 生命周期断言过——u7 code-gen 在案）。

## 结论

自动层全绿（实测数倍余量）；**NFR3.2/NFR3.5 的 60fps 主体与体感③④⑤由门人裁决「Approve（使用中验）」（2026-11-01）**——门上已呈具体操作指引（调试菜单千条样本/⌘⇧C/extension 全链/旧库迁移），日常使用中自然验收，发现问题走 runbooks 处置并回填本矩阵；如实状态=未由人完成验证。scalability 类目标不存在（单机无扩展面）。
