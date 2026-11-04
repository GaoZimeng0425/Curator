# Code Summary — u6-migration

> 生成执行：aidlc-developer-agent，15/15 计划步骤完成（TDD 红绿重构）；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` → TEST SUCCEEDED，**133/133 单测 + 4/4 UI = 137 全绿**（既有 116 零削弱零删除 + 新增 21）。四门全过：swiftformat --lint 0、swiftlint 0 error（47 warning 为存量风格校准）。

## 文件创建/修改

**新建（8 源 + 1 测试）**：`Curator/Migration/`——Migration.swift（模块边界注释）、MigrationState.swift（UserDefaults 完成标记）、LegacyStoreReader.swift（可失败只读 `init?(url:)`+`allowsSave:false`，不继承 fatalError——nfr-req R-01 落地）、MigrationReport.swift（值对象族+MigrationReportStore JSON 落盘——fd R-10）、LegacyReportSource.swift（DailyReportParser 退役封装只读）、ItemDraftSource.swift（key 唯一入口+临时实现调 URLNormalizer 零复制）、MigrationRunner.swift（编排：detect/run/retry/acceptResidualDiscrepancies）、MigrationFirstRunCardState.swift（U4 呈现契约，NFR6 委托注明）；`CuratorTests/MigrationRunnerTests.swift`（21 用例+LegacyFixtures 合成旧库全景）。

**修改**：CuratorApp.swift（移除 LibraryStore 挂载与 DirectoryWatcher——BR6.7 退役；首启挂接 MigrationRunner 检测即迁；`--curator-dump-stats` 改挂统一资料库口径；XCTest/`--curator-*` 宿主跳过自动迁移守卫——零真数据硬约束）；SettingsView.swift（移除报告根目录段，AC4.2.2；归档只读保留）；nfr-requirements/security-requirements.md（补 NFR5.1/6.1/7.1 子号锚点——nfr-req R-02 文档修订）；pbxproj/xcscheme 仅经 xcodegen 再生。

## 九条留开项吸收对照（全部落地）

| 留开项 | 落点 |
|---|---|
| fd R-08（比对口径+接受残余出口） | verifyAndReport 只取 origin=report；acceptResidualDiscrepancies 显式确认写 completed+留档；用例钉死差异期新收录不污染 |
| fd R-09（draft 签名/字段集/关系） | draft(url:)/draft(name:) 两方法形；key 一致性对拍用例（URL 变体全表） |
| fd R-10（报告落盘载体） | MigrationReportStore：App Support/MigrationReport.json、UTF-8、passed/接受残余时写、永久保留；往返用例 |
| nfr-req R-01（fatalError 封装） | LegacyStoreReader 可失败+只读；损坏旧库用例：清单行不崩不写标记 |
| nfr-req R-02（子号锚点） | security-requirements.md 补 NFR5.1/6.1/7.1 行 |
| nfr-design R-01（载体写实） | 同 fd R-10；「只读」表述仅指旧 md/旧库 |
| nfr-design R-02（双名并一） | LegacyStoreReader=LegacyStateSource 落地，类型注释标注 |
| nfr-design R-03（NFR6 委托） | MigrationFirstRunCardState 独立契约文件注明委托 U4 |
| infra R-01/R-02（零网络断言/挂钩） | 测试读源码断言无网络 import；本计划对照表即落点 |

## 测试覆盖摘要

- 新增 21 用例全绿；全景十项+退役零重扫（行为+源码双钉）+key 对拍+零网络扫描全覆盖。
- 覆盖率双口径：**U6 新增文件 86.76%**（367/423）≥80% ✅；全 target 64.53%（4046/6270，存量 Views 缺口拉低）——挡合入口径按全项目留开项 build-and-test 人门定夺。

## 关键偏差（如实）

1. Step 6/9 部分用例 Red 批次即绿（Step 4 编译切片先行）——核心新行为均有真实红→绿记录。
2. 测试宿主（XCTest/`--curator-*`）跳过自动迁移守卫——测试不能写真实用户目录（零真数据硬约束）；生产路径不受影响。
3. VerificationResult.actual 采用与 baseline 同构 BaselineCounts（形状细化非语义变更）。
4. `--curator-dump-stats` 改挂统一资料库口径（报告通道退役后旧统计恒零）。
5. 旧库默认路径为约定式镜像（UserStateStore 不暴露路径且禁改，注释说明依据）。
6. LibraryStore/DirectoryWatcher 类型保留（退役=零监听零重扫行为面，AC4.2.1 行为+源码双钉；类型文件按「既有 store 不动」未触碰）。

## 未执行测试

无（真实旧库一次性手动迁移验收列入 build-and-test 人门呈报——cicd 设计既定）。
