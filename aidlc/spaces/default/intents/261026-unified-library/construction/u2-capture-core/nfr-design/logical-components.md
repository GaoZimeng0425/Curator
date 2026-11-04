# 逻辑组件清单 — u2-capture-core

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。library 类型单元；为 Infrastructure Design 提供组件视图。

## 组件清单

| 组件 | 职责 | 故障域 | 爆炸半径 |
|---|---|---|---|
| C-1 CaptureService | 收录编排（W1：识别→find 判重→抓取→upsert 恰一次）与补抓（W2）；@Observable | 进程内 | 编排失败仅影响单次收录；不持有持久状态（一切经 C1 端口） |
| C-2 CaptureTypeInference | 类型识别纯函数（BR2.1，enum + static） | 无（纯函数） | 零 |
| C-3 MetadataFetcher | 两个 GET（HTML+favicon）、两层超时（2s/4s）、字节封顶（8MB/1MB）、og:meta 字符串提取；U2 侧唯一出网点 | 网络与会话工厂 | 失败全部降级化（裸链接/无图标），不阻断收录（NFR5） |
| C-4 C2 端口面 | `CaptureSubmitting.submit` 实现 + `CapturePayload/CaptureOutcome(created/existing)` 契约形状（Q1=A 定稿） | 类型边界 | 契约级；U3/U4 消费 |
| C-5 C3 挂点 | `ImageStoring` 协议注入位（favicon/图片落盘归 U3）；U2 零文件写入 | 边界协议 | U3 未就绪时 favicon 不持久化（仅抓取结果内部） |

## 隔离与共享资源

- **零共享持久资源**：U2 不拥有任何存储——判重/落库/更新全经 C1 端口（u1 容器）；文件落盘全经 C3 挂点（u3）。组件间唯一耦合是 C-1 对 C-2/C-3/C-5 的编排调用与 C1 端口注入。
- **网络隔离**：会话工厂集中全部网络策略（C-3 私有）；其余组件网络 import 禁止（设计约束，code 期审计断言）。
- **测试边界**：C-1 以 inMemory C1 实现 + mock fetch 注入测编排；C-3 以 URLProtocol stub 断言「两 GET、各超时、字节上限」；C-2 纯函数直测。

## NFR 方案落点

| ID | 方案 | 落点 |
|---|---|---|
| NFR2 | 收录路径 ≤1 分钟：fetch 硬上界 4s（两层超时）+ 编排无等待外阻塞 | C-1/C-3 |
| NFR4 | 无半写：降级整条入库；补抓失败条目不变 | C-1 |
| NFR5 | 网络降级不阻断：fetch 失败→裸链接、favicon 失败→无图标（独立降级） | C-3 |
| NFR7.3 | 两 GET/两层超时/字节封顶/无页面资源，全收敛于会话工厂 | C-3 |
| NFR7.4 | 抓取内容不可信输入：字符串提取无解析语义，只拼接 searchText | C-3/C-1 |
