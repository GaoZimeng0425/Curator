# 业务规则 — u1-bilibili-capture-pipeline

上游:需求 FR1/FR2/FR3/FR6、契约 C1-C3、故事 AC1.1.x/AC2.1.x/AC3.1.x/AC6.1.x。
修订:v2(对抗评审 2026-11-18)——消除 BR1.3↔BR2.1 触发环(改为单次 API 调用回填 bvid)、钉死落盘侧 id 派生口径、补齐 Exception 要素。

## Rules(源真相)

```yaml
rules:
  - id: BR0.1
    name: 存量不可变边界
    trigger: 任何路径
    condition: URLNormalizer.key 与存量条目 id
    action: 一律不动;canonical 判重/id 派生只对新收录生效
    exception: 无(不可越)
    priority: 0(高于一切)
    source: FR3.3, AC3.1.3/3.1.4, ADR-003

  - id: BR1.1
    name: B 站链接识别
    trigger: 收录 submit(payload.source == .url)
    condition: URL host 为 bilibili.com|www.bilibili.com|m.bilibili.com(路径 /video/BV…|/video/av…)或 b23.tv(任意路径)
    action: 走 B 站分支;番剧 ss/ep、live.bilibili.com、其余一切 → 不识别,回落既有通用路径
    exception: URL 无法解析 → 既有降级裸链接路径
    priority: 1(最先判定)
    source: FR1.1/FR1.4, AC1.1.2

  - id: BR1.2
    name: 短链解析
    trigger: BR1.1 命中且 host 为 b23.tv
    condition: 经既有重定向口径(≤5 跳、4KB 封顶、GET-only)取最终地址
    action: 最终地址重过 BR1.1(应得 BV/av 直链形态)
    exception: 解析失败(超时/风控/环)→ 保留原始 b23 URL,流程按通用路径继续(不补全,AC1.1.3)
    priority: 2
    source: FR1.2, 契约 C2

  - id: BR2.1
    name: 元数据单次调用(兼 bvid 回填)
    trigger: BR1.1/BR1.2 得到直链形态(BV 或 av)
    condition: C3 GET 一次,键=bvid(BV 形态)或 aid(av 形态);512KB 封顶、8s/15s、无重试
    action: >
      code==0 且 data.title 非空 → 映射:title/description(折 500,复用 FetchedMetadata 既有
      description 字段)/coverURL(升 https)/durationSeconds/ownerName 进扩展字段;
      响应 data.bvid 为唯一权威,交 BR1.3 构造 canonical;
      成功时 site=url.host(bilibili.com),favicon 沿既有站点根口径独立抓取、失败独立降级(既有)。
    exception: >
      code==-404 → 抛既有 httpStatus(404)=「链接已死」拒收(AC2.1.2);
      其余一切失败(含 av 键无响应)→ 整体回落既有通用 HTML 抓取,扩展字段 nil(AC2.1.3)。
    priority: 3
    source: FR2.1/2.2/2.5/2.6, AC2.1.1-2.1.5, 契约 C3;出网次数=1(短链另+1,与可行性评估一致)

  - id: BR1.3
    name: canonical 构造(响应回填)
    trigger: BR2.1 成功返回
    condition: 以响应 data.bvid 为准(bvid 大小写原样保留);不自行拼接直链里的 bvid
    action: canonicalURL = https://www.bilibili.com/video/<响应 bvid>
    exception: 无 bvid 的成功响应(形状异常)按 BR2.1 失败处理
    priority: 4
    source: FR1.3, AC1.1.1/AC1.1.4

  - id: BR2.2
    name: 显式传入优先
    trigger: 编排落盘前的字段合并
    condition: payload 已带 title/cover(扩展/MCP 显式传入)
    action: 接口结果只补空缺字段,不覆盖显式值;author/duration 无显式入口,恒为补全
    exception: 扩展未传且接口失败 → 保持 nil(不猜)
    priority: 5
    source: FR2.4, AC2.1.4

  - id: BR3.1
    name: 双段判重与 canonical 落盘口径
    trigger: .url 收录(既有判重点,位置不动)
    condition: >
      第一段=原始 URL 派生 key(既有逻辑);第二段=canonicalURL 存在且与原始 URL 派生 key 不同时,
      以 canonical 派生 key→id 再查。
    action: >
      任一段命中 → 返回 .existing(既有定位行为);
      两段皆未命中 → 新建条目:id 与 canonicalKey 一律由 canonicalURL 派生(与第一段未来判重天然同键),
      item.url=canonicalURL,author/duration 随 cover/description 补空缺写入。
    exception: canonical 缺失(非 B 站/短链失败/接口失败)→ 完全既有单段行为(AC3.1.3)
    priority: 6
    source: FR3.1/3.2, AC1.1.1/AC3.1.1/3.1.2

  - id: BR6.1
    name: 入口透明与文档
    trigger: 任一入口(快捷面板/拖拽/分享/扩展/MCP create)
    condition: 全部入口已收敛 WikiCaptureService.submit
    action: 零入口改造;AgentManual 增补 B 站自动规范化/补全与新字段说明
    exception: 无消费路径例外(所有入口同径)
    priority: 7
    source: FR6.1/6.2, AC6.1.1/6.1.2
```

## 冲突消解策略

BR0.1 不可越;BR1.1→1.2→2.1→1.3 串行(BR2.1 兼职 bvid 回填,单次出网);BR2.2 在 BR3.1 落盘前合并;识别类 first-match。
