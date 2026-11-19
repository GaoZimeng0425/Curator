# 测试结果 — bilibili-capture（Performance Validation）

> 输入：u2/u3 [performance-requirements](../../construction/u2-video-presentation/nfr-requirements/performance-requirements.md)（目标定义）、[dashboards](../observability-setup/dashboards.md)（验证承载面）。口径：单机无自动化性能套件——结果=评审断言在案 + 眼验待办，如实区分。

## 已验证（代码评审断言，三单元对抗评审在案）

- WebView 懒加载/销毁门控（NFR-P1 u3）：cover 态零 WebView 实例、dismantle→stopLoading、五态至多一个——评审哈希级核验 + InlinePlayerTests 钉桩。
- 渲染零出网零 IO（NFR-P1/P3 u2）：DurationBadge/meta 行全纯函数 + 既有 Kingfisher 链路——评审 diff 核验。
- SwiftUI diff 仅按 item 与 phase 驱动（NFR-P3 u3）：onChange(item.id) 归零语义钉用例。

## 待眼验（体感面板，发布后人工）

- 播放启动 <3s（NFR-P2 u3，网络正常时）。
- 网格滚动流畅性（时长角标 overlay 无重排）、浅色模式可读性。
- Activity Monitor：WebContent 至多一个实例（长时间使用无残留）。

## 结论

无可自动化执行的负载/性能趟（口径即零负载面）；已验证面全部经评审闭环，待验面收敛于九项眼验清单。
