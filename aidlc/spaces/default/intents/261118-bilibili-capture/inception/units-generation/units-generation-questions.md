# 单元分解问卷 — bilibili-capture

> 分解方案与意图待办(IB1-IB3)一致,范围关卡已批;派生项按授权代答。

## Q1. [架构] 单元边界策略?

- A. 按能力域垂直切 3 单元:收录管线(数据+逻辑)/ 视频呈现(ui)/ 内嵌播放器(ui)
- B. 单一大单元
- X. Other (please specify)

[Answer]: A(代答:范围文档交付次序已批;组件目录 11 组件按归属分捆)

## Q2. [架构] 粒度?

- A. 粗粒度 3 单元(沿「流程成本∝单元数」教训,单元切大)
- B. 细粒度 5-7 单元
- X. Other (please specify)

[Answer]: A(代答)

## Q3. [架构] 依赖与并行?

- A. u1 为地基(u2/u3 各自依赖 u1);u2 与 u3 相互独立可并行(真实依赖只有字段与 canonical 地址)
- B. 串行 u1→u2→u3
- X. Other (please specify)

[Answer]: A(代答:拓扑只描述依赖;经济顺序(先谁后谁)留给 Delivery Planning)

## Q4. [架构] 骨架单元?

- A. u1 = 走通骨架薄片(team.md Walking Skeleton ON):识别→归一→API→判重→落盘端到端可运行可眼验
- X. Other (please specify)

[Answer]: A(代答:intent-backlog IB1 已标注骨架单元)

## Q5. [架构] 单元 kind?

- A. u1=library(纯功能代码,无独立运行时)、u2=ui、u3=ui
- B. 全部不打 kind(全设计矩阵)
- X. Other (please specify)

[Answer]: A(代答:kind 决定构造期设计面,u2/u3 是界面面,u1 是功能逻辑)
