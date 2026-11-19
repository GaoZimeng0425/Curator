# 倡议简报 — bilibili-capture

## Upstream Inputs(上游输入)

intent-statement / stakeholder-map(意图澄清)、feasibility-assessment / constraint-register(可行性)、scope-document / intent-backlog(范围)、wireframes(粗线框);market-research、team-formation 按条件跳过。

## 意图与问题

Curator 对 B 站视频「收得下但收不好、收下后看不到」。本倡议补成闭环:**收得全**(元数据齐全+b23/BV 判重归一)+ **能回看**(详情页内嵌播放器,用户拍板)。目标用户=本人;主观验收;机会驱动(UI 重构合入 main 后的既定方向下一步)。

## 可行性与风险要点(上游:feasibility-assessment.md / raid-log.md)

**可行,低风险**:五项能力全部落在既有先例内(GitHubRepoDetection API 分支模式/字段扩展兼容/系统 WKWebView 零新依赖);每条故障路径有降级,收录永不阻断。
关键风险:B 站公开 API 无 SLA(中/中,降级兜底);嵌入播放器兼容性(中/低,回退打开原链)。
待裁决 1 项:测试执行口径(team.md TDD 姿态 vs 仓库 AGENTS.md 不跑测试)——构造阶段入口确认,建议按 AGENTS.md。

## 范围边界(上游:scope-document.md)

- **In(7 项,S1-S7)**:识别与规范化 / API 元数据 / 判重归一 / author+duration 字段 / 内嵌播放器 / 呈现层(角标+meta+封面)/ 三入口透明。
- **Out(用户亲答 Q7/Q8)**:番剧影视直播、其它视频站、离线缓存、社区数据、多 P 拆条。
- **约束**:出网走既有唯一收口;ATS https;ItemType 闭集;样式全 token;零新第三方依赖。

## 概念视觉(上游:wireframes.md)

零新屏:网格卡=封面+右下时长角标;详情页=meta 行追加 UP 主/时长 + 封面中央播放键 → 点击原位换入 B 站播放器(不可用变暗回退「在 B 站打开」)。粗线框评审 READY(2 条 P3 措辞级已接受)。

## 团队与交付计划(上游:intent-backlog.md)

单人 + AI 协作,单主干 squash 合入 main。3 个候选交付单元,依赖优先+走通骨架:
**IB1 收录链路薄片(走通骨架,先行)→ IB2 呈现层 → IB3 内嵌播放器**。

## Go / No-Go 建议

**GO**。价值明确(用户亲答两条腿)、可行性已验证(API 实测)、风险有降级、成本可控(3 单元、零新依赖、既有模式复刻)。
