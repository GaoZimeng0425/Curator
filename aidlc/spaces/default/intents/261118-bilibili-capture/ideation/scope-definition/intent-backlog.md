# 意图待办(Proto-Units)— bilibili-capture

## Units(候选交付单元)

| ID | 名称 | 内容 | MoSCoW | 依赖 | 备注 |
|---|---|---|---|---|---|
| IB1 | 收录链路薄片 | B 站 URL 识别(b23/BV/av/m 子域)+ 短链解析 + canonical 归一 + 二次判重 + API 元数据(封面/时长/UP 主/简介)+ author/duration 字段落盘;三入口透明受益;全部出网走既有收口 | Must | 无 | **走通骨架单元**:team.md Walking Skeleton ON,第一交付单元即此端到端薄片 |
| IB2 | 视频呈现层 | 网格卡时长角标(Design token 化)、详情 meta 行 UP 主/时长、远程封面块(Kingfisher) | Should | IB1 | 纯呈现,无网络无存储变更 |
| IB3 | 内嵌播放器 | 详情页封面+播放键懒加载 WKWebView(player.bilibili.com,JS 开、独立实例、导航拦截沿用 MarkdownHTML 先例);不可播回退打开原链 | Must | IB1 | 回看是用户拍板的两条腿之一;风险已由降级矩阵兜底 |

## Notes(切分说明)

说明:
- BiliSail 参考核对(github.com/CKopoer/BiliSail 的 packages/bili_api)不设独立单元——功能设计阶段按需核阅(RAID D3)。
- 单元切分遵循「流程成本∝单元数」教训(2026-11 评估):3 个单元为最小充分切分,IB2 体量小,若设计阶段判定可与 IB1 合并交付则合并。
