# Build and Test 总结

## 构建总览与前置

- 双栈构建全过（Swift 两 target + extension wxt/TS）；零环境变量、零本地服务；`extension/` 首次需 `npm install`。
- 已知环境事项：Xcode 27 签名需 `CODE_SIGNING_ALLOWED=NO`（u3 裁决，project.yml 在案）。

## 测试类型清单

- build-instructions / integration-test-instructions（Standard 策略——跨单元边界由单元套件真回环/真容器用例承载）/ performance-test-instructions（自动计时断言+手动体感双层）/ security-test-instructions（契约断言+静态检查）。

## 各单元覆盖期望 vs 实际

| 单元 | 新增文件覆盖（目标 ≥80%） | scoped 结果 |
|---|---|---|
| u1 | 达标（code-summary 在案） | 31/31 |
| u2 | 达标 | 30/30 |
| u3 | 92.31–100% | 52/52 |
| u4 | 达标 | 31/31 |
| u5 | 80.56–100%（合计 88.8%） | 39/39 |
| u6 | 达标 | 21/21 |
| u7 Swift | 90.40–100%（增量合计 93.2%） | 27/27 |
| u7 extension | 94.31%（All files） | 48/48 |

## Target Verification Matrix

见 `test-results.md`（终版）。唯一待人门项：**T-cov-80-target 全 target 口径裁决**（71.13% vs 80%——预留访谈级决策）；唯一 N/A：T-ci（计划运行无 CI 豁免，ci-pipeline 阶段正式记录）。

## 就绪评估

- **build-ready：是**（双栈 EXIT=0）
- **test-ready：是**（238+48 全绿，四门全过，追溯门 pass）
- **deployment-ready：待Operation 阶段**（本地打包脚本流程，team.md Deployment）

## 已知限制与遗留项

1. 全 target 覆盖率 71.13%<80%（存量 Views/ 零测试——口径裁决项）。
2. 手动体感清单 4+1 项待人门勾选（无头测试测不了真实帧率/真机浏览器/真实旧库）。
3. u4 AX audit 历史偶发**未复现**（本轮一次通过，跟踪项关闭；如后续复现归 u4 补测试）。
4. 追溯执行中修复 3 处登记完整性（见 cross-unit-traceability.md）——零行为变更。
