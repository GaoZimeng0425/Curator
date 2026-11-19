# 范围澄清问卷 — bilibili-capture

> 本阶段问题均可由已确认的意图答案(意图声明 Q1/Q3/Q7/Q8/Q9)与团队实践(team.md Walking Skeleton=ON)推导,按用户授权代答;推导链已注明,关卡可否决。

## Q1. [产品] 最小可用范围是什么?

- A. 「收得全 + 能回看」两条腿齐备才算 V1 有价值(意图声明 Q1=两者一起补)
- B. 先只做收得全,回看后续补
- X. Other (please specify)

[Answer]: A(代答,推导自意图声明 [Q1]:用户亲答「两者一起补」)

## Q2. [产品] 必须项 vs 锦上添花?

- A. Must=B 站识别/规范化+元数据补齐+判重归一+内嵌播放;Should=网格时长角标、详情 meta 行等呈现层
- B. 全部 Must
- X. Other (please specify)

[Answer]: A(代答:Must 对应 [Q1] 两条腿;呈现层是承载方式,Should 级——缺了功能仍成立,只是观感降)

## Q3. [架构] 能力间依赖?

- A. 呈现(角标/meta/封面)依赖新字段落盘;播放器依赖 canonical BV 地址;字段与规范化是公共地基
- B. 相互独立
- X. Other (please specify)

[Answer]: A(代答,推导自可行性评估 §2/§5)

## Q4. [产品] 排序偏好?

- A. 依赖优先 + 走通骨架:先做收录链路端到端薄片(识别→规范化→API→判重→落盘),再做呈现,最后播放器
- B. 价值优先(先播放器)
- C. 风险优先(先验证嵌入播放器可行性)
- X. Other (please specify)

[Answer]: A(代答:team.md Walking Skeleton=ON 要求第一交付单元为可运行端到端薄片;播放器风险已由降级矩阵兜底,不必风险先行)

## Q5. [产品] 有无绑定具体能力的硬截止?

- A. 无(单人项目,无外部截止)
- X. Other (please specify)

[Answer]: A(代答,推导自意图声明:无时间性诉求)
