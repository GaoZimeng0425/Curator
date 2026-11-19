# 用户故事 — bilibili-capture

上游输入:需求 `inception/requirements-analysis/requirements.md`(FR/NFR 逐条映射见 traceability.json)、CodeKB business-overview/component-inventory、团队实践 team-practices。

故事组与需求域一一对应(FR1→US1…FR6→US6);AC 用 Given/When/Then;IDs 为永久追溯键。

## US1 链接识别与归一

### US1.1 收藏 B 站链接自动归一(Must Have)

作为资料库主人,我想粘贴/分享/拖拽任意形态的 B 站视频链接(b23 短链、BV/av 长链、手机页)都收成同一条规范条目,以便库里不因链接形态不同而生重复。

- **AC1.1.1** Given b23.tv 短链,When 收录完成,Then 条目 url 为 `https://www.bilibili.com/video/<bvid>` 且 id 由该 canonical 地址派生
- **AC1.1.2** Given 番剧(ss/ep)或直播链接,When 收录,Then 走既有通用收录路径(不识别、不补全),条目照常落盘
- **AC1.1.3** Given b23 短链解析失败(超时/风控),When 收录,Then 保留原始 URL 照常收录,不报错阻断
- **AC1.1.4** Given av 号链接,When 收录,Then 经接口解析出 bvid 后按 AC1.1.1 归一

INVEST:独立(FR1 地基);价值=意图原始痛点;小(单一归一职责)。依赖:无。

## US2 收录即完整

### US2.1 B 站视频收录自动补全元数据(Must Have)

作为资料库主人,我想收下一条 B 站视频就得到标题/封面/时长/UP 主/简介齐全的条目,以便不回头手工补信息。

- **AC2.1.1** Given 未收录过的 B 站视频链接,When 收录完成,Then 条目含 title(接口标题)、cover(https 封面)、duration(秒)、author(UP 主)、description(简介,同既有 500 字符口径)
- **AC2.1.2** Given 接口返回 code=-404(已删视频),When 收录,Then 按既有「链接已死」口径拒收并提示,不落条目
- **AC2.1.3** Given 接口其它任何失败(网络/限流/形状不对),When 收录,Then 回落通用抓取路径照常收录(元数据可残缺),收录动作本身不失败
- **AC2.1.4** Given 扩展/MCP 已显式传入 title/cover 等字段,When 接口补全,Then 只补空缺字段,不覆盖显式传入值
- **AC2.1.5** Given 封面图床返回 http 地址,When 写入 cover,Then 已升 https

INVEST:独立于 UI;依赖 US1.1(识别命中才走补全)。

## US3 不重复

### US3.1 同一视频不因链接形态重复成条(Must Have)

作为资料库主人,我想同一视频换任何形态链接再收都判重,以便库保持干净。

- **AC3.1.1** Given 库中已有该视频(经 b23 收录,canonical id),When 我再用 BV 长链收录,Then 返回「已存在」并定位既有条目,不新建
- **AC3.1.2** Given 原始 URL 快速判重未命中,When canonical 判重命中,Then 同样返回「已存在」(二次判重)
- **AC3.1.3** Given 任何非 B 站链接,When 收录,Then 判重行为与现状完全一致(URLNormalizer 不动,存量 id 不变)
- **AC3.1.4**(边界,已接受风险 R-01)Given 功能上线前的存量 b23 条目,When 再收同视频 BV 长链,Then 仍会成新条目——canonical 判重仅对新收录生效,存量重复由用户手工清理(与「不迁移不回填」裁定一致)

INVEST:依赖 US1.1;验收即意图 Success Metrics 第 3 条。

## US4 站内回看

### US4.1 详情页直接播放视频(Must Have)

作为资料库主人,我想在详情页点一下就在库里看视频,以便回看不用跳去 B 站重新找。

- **AC4.1.1** Given 视频条目(有 cover),When 打开详情页,Then 描述与正文之间呈现 16:9 播放区:封面(Kingfisher,失败退站点图标)+ 中央播放键,此时无 WebView 实例
- **AC4.1.2** When 点击播放键,Then 原位换入 B 站官方嵌入播放器并 autoplay;进度/音量/全屏为播放器自带
- **AC4.1.3** Given 播放器内点击外链,When 导航发生,Then 拦截并交系统浏览器打开(库内不跳走)
- **AC4.1.4** When 切换条目或收起浮层(Esc),Then WebView 即刻卸载、播放停止
- **AC4.1.5** Given 播放器加载失败/明确拒绝,When 判定不可用,Then 封面压暗 + 显示「在 B 站打开」回退按钮(点击=既有打开原链动作);判定在点击后按结果进行,收录时不预检
- **AC4.1.6** Given 播放键,When 仅用键盘,Then Tab 可聚焦、Enter 可触发(无障碍)

### US4.2 存量条目播放兼容(Should Have)

作为资料库主人,我想改造前收的 B 站条目也能播,以便旧收藏不被落下。

- **AC4.2.1** Given 存量条目 url 为 BV/av 可解出 bvid 的地址,When 打开详情,Then 播放键可用(实时解析,不落盘改写)
- **AC4.2.2** Given 存量条目 url 仅 b23 短链,When 打开详情,Then 播放区退化为「在 B 站打开」(不现场出网解析,不猜)

## US5 视频可见性(呈现)

### US5.1 网格卡时长角标(Should Have)

作为资料库主人,我想在网格里一眼看出视频多长,以便按时间挑着看。

- **AC5.1.1** Given 卡片封面图加载成功且条目有 duration,When 卡片渲染,Then 封面右下角显示时长角标(mm:ss / h:mm:ss,monospacedDigit)
- **AC5.1.2** Given 无 duration 字段或封面处于占位/失败态,When 卡片渲染,Then 不显示角标(不猜时长)
- **AC5.1.3** 角标样式全部来自 Design token,视图层零魔法数

### US5.2 详情 meta 行补全(Should Have)

作为资料库主人,我想详情页看到 UP 主和时长,以便不点开就知道来源与成本。

- **AC5.2.1** Given 条目有 author/duration,When 详情渲染,Then meta 行呈现「… · UP 主名 · 时长」;缺哪个不显示哪个
- **AC5.2.2** 列表模式详情与网格浮层详情行为一致(同一详情页)

## US6 入口一致性

### US6.1 任意入口行为一致(Must Have,验证型)

作为资料库主人(及我授权的整理代理),我想从快捷面板、浏览器扩展、分享、拖拽或 MCP 任何入口收 B 站链接,得到的都是同一条规范完整条目,以便不需要记住特殊入口规则。

- **AC6.1.1** Given 四个界面入口+MCP create,When 提交同一 b23 链接(先各收一条不同视频抽验),Then 每个入口的条目都满足 AC1.1.1/AC2.1.1(归一+补全对全入口生效,入口代码零改动)
- **AC6.1.2** Given AgentManual 已更新,When 代理读取,Then 可知 B 站链接自动规范化补全、新字段 author/duration 可读可用

## Priorities & Dependencies

- Must:US1.1、US2.1、US3.1、US4.1、US6.1;Should:US4.2、US5.1、US5.2(av 号归一已并入 US1.1 的 AC1.1.4);Won't(本版):排除项全表(见需求 Out of Scope)。
- 依赖链:US1.1 →(US2.1、US3.1)→ US4.1/US4.2;US5 依赖 US2.1 的字段;US6 是横切验证。
- MVP 边界正式裁定在 Delivery Planning;本层优先级为输入。
