# 负载测试计划 — bilibili-capture

> 输入：u2/u3 [performance-requirements](../../construction/u3-inline-player/nfr-requirements/performance-requirements.md)（单机渲染/播放延迟目标；u2 同目录同口径）、[dashboards](../observability-setup/dashboards.md)（体感面板=眼验承载）。单人本地工具：无并发/吞吐/伸缩负载面——**不做负载测试**（发明即过度设计；build-and-test/performance-test-instructions.md 同裁定在案）。

## 计划（如实：零负载用例）

| 模板负载面 | 本意图口径 |
|---|---|
| 压测/RPS/并发 | N/A——单用户桌面应用，无服务端 |
| 伸缩/自动扩缩 | N/A——无容量面 |
| 容量规划 | N/A——资料库规模由既有文件树承载（本意图零新增存储结构，仅增量 frontmatter 键） |

## 等价验证面

性能 NFR 的验证=对抗代码评审断言（三单元评审在案：懒加载门控/零常驻/纯函数渲染）+ 用户眼验（体感面板，九项清单含播放启动与滚动）。
