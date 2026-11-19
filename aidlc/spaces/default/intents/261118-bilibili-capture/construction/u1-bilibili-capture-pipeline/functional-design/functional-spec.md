# 功能规格 — u1-bilibili-capture-pipeline

上游:requirements(FR1/FR2/FR3/FR6)、stories(AC)、components、contract-summary、unit-of-work。设计层文档——只有接口级示意,不含实现码。

## Workflow W1: B 站视频收录主流程

触发:任一入口提交 URL 载荷(全部入口已收敛 submit)。

```
submit(url)
  ├─ BR1.1 识别:非 B 站 → 既有通用路径(本单元不参与)
  │   ├─ 番剧 ss/ep、live → 通用路径(AC1.1.2)
  │   └─ b23.tv → BR1.2 短链解析(≤5 跳/4KB,经 MetadataFetcher GET 原语族收口;
  │       自动跟跳/手动 3xx 双形态一律取响应对象上的最终地址,2026-11-19 对抗评审修订)
  │       → 失败则按原始 URL 走通用路径(AC1.1.3)
  ├─ 第一段判重(原始 URL 派生 key,既有逻辑,一字不动)
  │   └─ 命中 → .existing(终止)
  ├─ BR2.1 元数据单次调用(键=bvid 或 aid;code==0→映射五字段+回填权威 bvid;
  │       -404→httpStatus(404) 拒收(AC2.1.2);其它失败→回落通用抓取,扩展字段 nil)
  ├─ BR1.3 canonical 构造:canonicalURL = /video/<响应 bvid>(大小写原样)
  ├─ BR3.1 第二段判重:canonical 派生 key≠原始 key → 重派生 id 再查
  │   └─ 命中 → .existing(含定位)(AC3.1.1/3.1.2)
  ├─ BR2.2 合并:显式传入优先,接口补空缺(author/duration 恒补)
  └─ 落盘:id/canonicalKey 一律由 canonicalURL 派生;item.url=canonicalURL;
          frontmatter 增 author/duration(cover 之后、combo 之前,契约 C1)
```

<!-- Text fallback: 收录编排为串行决策流:识别(B 站与否/短链/番剧直播排除)→ 原始 URL 判重 → 短链解析与 canonical 归一 → API 元数据(带 -404 拒收与失败回落)→ canonical 二次判重 → 显式优先合并 → 落盘。 -->

## Workflow W2: 失败与降级矩阵(本单元视角)

| 故障点 | 行为 | 规则 |
|---|---|---|
| 短链解析失败 | 原始 b23 URL 按通用路径收录(残缺条目) | BR1.2 |
| API -404 | 「链接已死」拒收,不落条目 | BR2.1 |
| API 其它失败 | 回落通用 HTML 抓取 | BR2.1 |
| av 换 bvid 失败 | 同上(回落) | BR1.3 |
| cover 图床 http | 写入前升 https | BR2.1 |

降级原则:收录动作永不因 B 站侧故障而失败(除「视频已删」拒收)。

## 实体-关系视图(派生自 entities.md)

```mermaid
erDiagram
  BilibiliVideoRef ||--o{ 静态函数 : "构造(C2)"
  BilibiliVideoInfo ||--|| FetchedMetadata : "映射扩展字段"
  FetchedMetadata ||--o{ WikiItem : "补空缺落盘"
  BilibiliVideoInfo {
    string bvid PK
    string title
    string coverURL
    int durationSeconds
    string ownerName
    string description
  }
  WikiItem {
    string id PK
    string url
    string cover
    string author
    int duration
  }
```

<!-- Text fallback: BilibiliVideoInfo(API 解码)映射为 FetchedMetadata 扩展字段,经编排补空缺落盘为 WikiItem(url=canonical,id 由 canonical 派生,+author/+duration);BilibiliVideoRef 由 C2 四静态函数构造。 -->

## 规则摘要(派生自 rules.md)

| 规则 | 一句话 | 溯源 |
|---|---|---|
| BR0.1 | URLNormalizer 与存量 id 不可触碰 | FR3.3/ADR-003 |
| BR1.1-1.3 | 识别→短链解析→API 回填 bvid→canonical 构造(番剧/直播排除) | FR1 |
| BR2.1/2.2 | API 单次补全(兼 bvid 回填)+显式优先+-404 拒收+失败回落 | FR2 |
| BR3.1 | 双段判重+**新建 id 由 canonical 派生** | FR3 |
| BR6.1 | 入口零改造+AgentManual 更新 | FR6 |

## 契约测试钉桩面(与实现同批交付,默认不执行——实践口径)

- BR1.1:识别表(BV/av/m 子域/b23/番剧/live/无关 URL)用例;
- BR1.3:canonical 构造与 av 回填;bvid 大小写保留;
- BR2.1:响应 fixture(code 0/-404/-其它;缺键;http 图床升级;500 截断);
- BR3.1:二次判重(b23 后 BV → existing;原始未命中 canonical 命中;存量 id 不变);
- BR2.2:显式 title/cover 不被覆盖。

## 无状态机说明

本单元无有状态实体生命周期(条目状态属既有 status 体系,不在本单元);W1 为纯编排决策流。
