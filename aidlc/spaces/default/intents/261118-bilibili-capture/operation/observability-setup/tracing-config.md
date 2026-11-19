# 追踪配置 — bilibili-capture

> 单机应用无分布式链路——AWS X-Ray 等追踪 N/A（上一意图同口径）。

## 等价追踪面（请求内阶段信号）

- **收录链**：MetadataFetchError 错误传播（httpStatus(404) 拒收 / nil 回落）——失败原因沿类型系统传递，契约用例钉住（-404/非 0/形状失败三分支）。
- **播放链**：NavigationOutcome 四态（didFail/timeout/httpRejected/normal）——WebView 生命周期信号收敛为 UI 状态机输入（u3 VideoPlaybackLogic），httpRejected 信号集为 A3 拒绝页构造期校准点（眼验项）。
- **跨进程**：extension→app 收录通道沿既有（本意图零触碰）。

## 结论

无跨服务 span 面；上述类型级信号即全部「追踪」——不引入运行时追踪框架。
