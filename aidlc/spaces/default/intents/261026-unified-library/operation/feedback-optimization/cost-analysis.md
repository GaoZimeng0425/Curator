# 成本分析 — u-全意图

> 输入：[deployment-log](../deployment-execution/deployment-log.md)、[alarms](../observability-setup/alarms.md)、[dashboards](../observability-setup/dashboards.md)。零云（无 Cost Explorer 面）——成本=单人开发时间与本地资源，如实呈报。

## 成本面

| 项 | 状态 |
|---|---|
| 云资源成本 | **0**（无任何云服务；各单元 infrastructure-specification 在案） |
| 运行成本 | 本机常驻一个桌面 app + 按需回环监听（随 app 起停）——可忽略 |
| 发布成本 | `./build.sh` 一键全自动 ~7min（含内联双栈门 ~5min，learning 在案不可绕） |
| 存储成本 | DMG 3.3M×2（current+previous keep-last）+ 测试 xcresult——本地可忽略 |

## 优化机会（如实两条，均已知非新发现）

1. **全 target 覆盖率缺口 71.13%**（口径 A 裁决在案的已知项）——补测路径=UI 场景测试 vs ViewInspector 属访谈级决策（新增依赖），留待有维护痛时再议。
2. **无（首日无更多数据）**——工具链/流程自动化已到位（xcodegen/build.sh/双栈门）；「运营辛劳」面仅剩 extension 首次开发者模式手动装载（MV3 本地形态不可免）。
