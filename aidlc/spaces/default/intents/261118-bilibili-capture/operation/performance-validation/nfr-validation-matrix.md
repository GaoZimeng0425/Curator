# NFR 验证矩阵 — bilibili-capture

> 输入：u2/u3 [performance-requirements](../../construction/u3-inline-player/nfr-requirements/performance-requirements.md)（u1 侧 NFR 为安全面，security-requirements 承载、门 A 用例钉桩）+ [dashboards](../observability-setup/dashboards.md)。目标 vs 实际，验证方式如实分栏。

## 验证矩阵

| NFR | 目标 | 实际 | 验证方式 | Verdict |
|---|---|---|---|---|
| u2 NFR-P1 渲染开销 | 角标/meta 零出网零 IO | 纯函数 + token 化，评审 diff 核验 | 代码评审 + VideoPresentationTests 钉桩 | Met（评审面）；眼验滚动 |
| u2 NFR-P2 状态披露开销 | imageLoaded 状态机零额外开销 | @State 原生机制，onChange 重置钉用例 | 同上 | Met |
| u2 NFR-P3 段模型开销 | meta 段按需渲染 | metaSegments 纯函数四态钉用例 | 同上 | Met |
| u3 NFR-P1 WebView 生命周期 | 点击前零实例/至多一个/销毁停载 | 五态门控 + dismantle stopLoading，评审核验 | 代码评审 + InlinePlayerTests | Met（评审面）；眼验 Activity Monitor |
| u3 NFR-P2 播放启动延迟 | <3s（网络正常） | B 站侧加载不受控 | 用户眼验（体感面板） | Pending 眼验 |
| u3 NFR-P3 详情页渲染 | diff 仅 item/phase 驱动 | onChange(item.id) 归零钉用例 | 代码评审 + 用例 | Met |
| u1 NFR-S1–S4 安全面 | 出网收口/https 升级/零凭据/信任边界 | GET 原语族收口、fixture 钉桩 | 门 A 全量执行 0 失败（build 34 在案） | Met |

## 结论

6/7 Met（评审+用例面），1 项（播放启动 <3s）待眼验——与既有「无 SLA、目标值人工查看」团队口径一致。
