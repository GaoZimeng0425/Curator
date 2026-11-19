# 范围文档 — bilibili-capture(V1)

## Upstream Inputs(上游输入)

- 意图声明:`ideation/intent-capture/intent-statement.md`(问题定义、Q1-Q9 亲答、边界与假设)
- 可行性评估:`ideation/feasibility/feasibility-assessment.md`(逐能力可行性与降级矩阵)
- 约束登记:`ideation/feasibility/constraint-register.md`(T1-T8/O1-O2/R1)

## In Scope(做)

| # | 能力 | 说明 | MoSCoW | 来源 |
|---|---|---|---|---|
| S1 | B 站视频识别与 URL 规范化 | b23.tv 短链(重定向解析)与 bilibili.com/m 子域的 BV/av 链接归一为 canonical BV 地址;番剧/直播不识别、回落通用收录 | Must | 意图声明 Q1(收得全) |
| S2 | 元数据补齐 | 公开 API 一次取标题/封面(pic 升 https)/时长(秒)/UP 主/简介;失败降级通用收录,-404 拒收 | Must | Q1;可行性评估 §1 |
| S3 | 判重归一 | canonical URL 二次判重,同视频不同链接不再重复成条 | Must | Q1;Q3(验收第 3 条) |
| S4 | 通用视频字段 | frontmatter 增 author/duration(通用字段,不绑 B 站;存量兼容) | Must(S1-S3 的载体) | 可行性评估 §3 |
| S5 | 详情页内嵌播放器 | 封面+播放键懒加载 WKWebView(player.bilibili.com,JS 必开);不可播回退「打开原链」 | Must | Q1(能回看)+Q9(形态拍板) |
| S6 | 呈现层 | 网格卡时长角标、详情 meta 行 UP 主/时长、远程封面块 | Should | Q1 承载方式 |
| S7 | 入口透明 | 快捷面板/浏览器扩展/MCP create 三入口自动受益,无需各自改造 | Must(随 S1-S3 天然成立) | 可行性评估 §1 |

## Out of Scope(不做,第一版)

来源:意图声明 Q7/Q8(用户亲答确认)——番剧/影视(ss/ep)与直播;YouTube 等其它视频站;视频离线缓存/下载;弹幕/评论/点赞等社区数据;多 P 分集拆条(归 BV 根)。

另:零新增第三方依赖(播放器用系统 WKWebView)——可行性约束 T7。

## 交付次序(依赖优先 + 走通骨架)

`team.md ## Walking Skeleton` 为 ON:第一交付单元做可运行端到端薄片。

1. **IB1 收录链路薄片**(S1+S2+S3+S4+S7):识别→规范化→API→判重→落盘,一眼可验(收一条 b23,库里的条目字段齐、再收判重)。
2. **IB2 呈现层**(S6):角标/meta/封面,依赖 IB1 字段。
3. **IB3 内嵌播放器**(S5):依赖 IB1 canonical 地址。

## 价值流

粘贴/分享 B 站链接(任意入口)→ 收录自动补全元数据并归一判重 → 资料库里按目录/标签组织、网格看封面时长 → 详情页直接回看 → agent 经 MCP 归位整理(既有闭环不变)。
