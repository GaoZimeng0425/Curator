# 安全需求 — u6-migration

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)。U6 kind=library；迁移器是唯一触碰旧数据面的单元。

## 认证与授权

本地单用户；无认证面。U6 **零网络能力**（不 import 任何网络框架——迁移全程本地文件与本地库）。

## 数据保护（迁移安全基线）

| ID | 需求 | 追溯 |
|---|---|---|
| NFR4.1 | **原始 md 永不写删**（BR6.6）：迁移任何阶段只读打开；测试内以迁移前后文件 SHA-256 哈希比对钉死 | NFR4、AC4.1.3、NEVER 规则 |
| NFR4.2 | **旧 SwiftData 库只读保留**（BR6.5）：迁移读旧库不写不删不迁走；孤儿 mark 原位保留 | NFR4、BR6.3 |
| NFR4.3 | **归并语义不可变**（BR6.2/6.1a）：迁移不得引入第二套 key 推导；draft 只经 C1 增补入口；测试断言迁移条目 key 与 U1 推导一致 | NFR4、AC4.1.4、ALWAYS 规则 |
| NFR4.4 | **新库写入经 C1 端口**：upsert/mark 原子语义由 U1 保证；迁移失败不产生半写条目（幂等重试收敛） | NFR4、FR6.2 |

## 数据保护补充锚点（nfr-requirements review R-02 子号锚点修订，随 u6 code-generation Bolt 落地）

> 原文以散文承载的 NFR5/NFR6/NFR7 在此落成可追溯子号需求行，供 traceability coverage 行指向。

| ID | 需求 | 追溯 |
|---|---|---|
| NFR5.1 | **损坏 md 降级不阻断**：单文件损坏（读不出 UTF-8）跳过入差异清单（kind=countMismatch + 文件名 detail），其余文件照常迁移；用户修文件或显式接受残余差异是收尾出口 | NFR5、BR6.6、错误矩阵、fd R-08 |
| NFR6.1 | **首启卡可访问性语义委托 U4 呈现**：全键盘可达与 VoiceOver 基线由 U4 的 MigrationFirstRunCard 落地（含「接受残余差异」确认动作可达性）；U6 只提供卡状态面（MigrationFirstRunCardState）与确认动作语义 | NFR6、nfr-design R-03 |
| NFR7.1 | **迁移器零网络**：迁移模块不 import 任何网络框架、不含网络符号（URLSession 等）；测试源码扫描断言钉死 | NFR7、infra R-01 |

## 威胁考量

- **数据丢失面收敛**：迁移是全项目最高风险写路径——防线=基线校验（BR6.4 归并后有效基线）+ 差异清单（BR6.3a 孤儿不阻断）+ 幂等重试（BR6.5）；无静默丢弃路径（孤儿留档、差异呈报）。
- **R-08 留开项安全侧**：比对口径限迁移自身产物（origin=report 条目与迁移挂载状态），避免用户差异期活动污染校验；「接受残余差异」出口须用户显式确认（不自动跳过校验）。
- **损坏 md**：只读不可修复，跳过入清单（countMismatch+文件名 detail），不阻断其余迁移（NFR5 降级精神）。

## 合规

无外部合规约束；迁移数据全程不出设备（NFR7 本地性）。
