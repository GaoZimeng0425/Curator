# 契约问卷 — bilibili-capture

> 边界与机制均可由单元 DAG/组件目录/既有架构推导,按授权代答。

## Q1. [架构] 有无对外暴露的公共 API?

- A. 无新增对外 API:MCP 8+2 工具签名不变(仅条目 frontmatter 多两个可选字段、手册文案更新);B 站 API 是我方**消费**的第三方接口,不是暴露面
- B. 有新增对外 API
- X. Other (please specify)

[Answer]: A(代答:需求 FR6 只有入口透明,无新端点)

## Q2. [架构] 单元间集成机制?

- A. 同一 app 进程内直接 Swift 调用;契约=共享类型形状(WikiItem 字段)+ 纯函数签名(BilibiliVideoLink),无网络/事件
- B. URL/消息
- X. Other (please specify)

[Answer]: A(代答:unit-of-work-dependency 集成点已注明)

## Q3. [架构] 契约归属?

- A. u1 拥有并定义两份形状(WikiItem 扩展、BilibiliVideoLink 签名);u2/u3 只消费
- X. Other (please specify)

[Answer]: A(代答:组件目录实体归属)

## Q4. [架构] 版本与破坏性变更策略?

- A. frontmatter 新键可选、旧档缺省 nil(向后兼容);字段语义变更走需求变更流程重签本契约
- X. Other (please specify)

[Answer]: A(代答:ADR-004 存量兼容口径)

## Q5. [架构] 边界错误/超时/重试行为?

- A. B 站接口:GET-only、8s/15s 双超时、无重试(收录幂等,失败即降级);code=-404 映射拒收;单元间为同步函数无网络语义
- X. Other (please specify)

[Answer]: A(代答:NFR1/NFR2 与可行性降级矩阵)
