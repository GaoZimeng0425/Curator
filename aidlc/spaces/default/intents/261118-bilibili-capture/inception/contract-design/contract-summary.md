# 契约总览 — bilibili-capture

上游输入:单元定义/依赖 `inception/units-generation/unit-of-work{,-dependency}.md`、组件目录 `inception/domain-design/components.md`、需求 `inception/requirements-analysis/requirements.md`。

边界共 3 条:2 条单元间(同进程共享形状)+ 1 条对外消费(第三方 API)。无我方对外暴露的新 API。

## Contracts(契约清单)

| ID | 边界 | 类型 | 机制 | 拥有方 | 消费方 |
|---|---|---|---|---|---|
| C1 | u1 → u2/u3:视频字段形状 | inter-unit | 共享 schema(同进程 Swift 值类型) | u1 | u2、u3 |
| C2 | u1 → u3:链接解析形状 | inter-unit | 共享 schema(纯函数签名) | u1 | u3 |
| C3 | B 站 web API ↔ u1 | external(消费) | HTTPS JSON(只读 GET) | 平台(我方消费) | u1(MetadataFetcher) |

## C1 视频字段形状(u1 → u2/u3)

WikiItem 扩展两个可选字段;frontmatter 键序新增于 cover 之后。缺省 nil=「无此信息」,渲染层不得猜。

```swift
// WikiItem(既有类型扩展;u1 拥有)
var author: String?        // frontmatter: author;UP 主/频道名;通用视频字段
var duration: Int?         // frontmatter: duration;单位秒;通用视频字段
var durationLabel: String? // 派生只读:duration 秒 → "mm:ss"/"h:mm:ss";nil 当 duration nil
```

```yaml
# frontmatter 键序新增段(u1 拥有;FrontmatterCodec)
known_order_insert:   # 编码键序在 cover 之后、combo 之前插入两键(非追加末尾)
  position: after cover, before combo
  keys:
    - author    # String?,可选
    - duration  # Int?,可选,紧随 author
compatibility: 旧档缺键解码为 nil;未知键 FrontmatterExtra 保真不变(既有)
```

破坏性变更策略:仅追加可选键;改语义/类型=破坏,需回需求与契约阶段重签。

## C2 链接解析形状(u1 → u3)

播放器由存量 item.url 现场解析,**不落盘改写**(ADR-003 边界)。

```swift
// BilibiliVideoLink(u1 拥有,纯函数零 IO)——u3 消费的完整表面
enum BilibiliVideoLink {
    static func bvid(fromDirect url: URL) -> String?
    //   仅静态解析直链:bilibili.com|www.|m. 的 /video/BV…;av 号返回 "av<数字>" 形态待编排期经 C3 换 bvid
    //   b23.tv 短链/番剧 ss/ep/live/一切非 B 站 → nil
    static func isShortLink(_ url: URL) -> Bool   // 仅 b23.tv(任意路径)
    static func playerURL(bvid: String) -> URL    // https://player.bilibili.com/player.html?bvid=…&autoplay=1&danmaku=0&high_quality=1
    static func canonicalURL(bvid: String) -> URL // https://www.bilibili.com/video/<bvid>
}
// u3 三态判定(2026-11-19 回签修订,原「bvid(fromDirect:) != nil → 可播」与 av 形态冲突):
//   bvid(fromDirect:) 返回 BV 形态(hasPrefix "BV")→ 可播(构造 playerURL);
//   返回 av 形态 或 isShortLink == true → 退化「在 B 站打开」;其它 → 不呈现播放区
// 口径统一:组件目录实体 BilibiliVideoRef(bvid/aid/canonicalURL/playerURL)是编排期构造的值,
// 其字段一律派生自上述四个静态函数;u3 不消费 BilibiliVideoRef,只消费静态函数。
```

破坏性变更策略(C2):函数签名与三态判定语义变更=破坏性,需回契约阶段重签并同步组件目录;**本文件 2026-11-19 已按 u3 功能设计评审回签三态判定(仅 BV 形态可播),BilibiliVideoLink.swift 头注释同步由 u3 代码生成更正**;b23 短链解析(编排期,经 C3 通道)字节封顶 **4KB**(取最终地址即止,不读全页)。

失败语义:静态形态可解但为短链(b23 存量条目)→ 播放区退化为「在 B 站打开」(AC4.2.2),不现场出网。

## C3 B 站 web API(对外消费,u1)

```yaml
endpoint: GET https://api.bilibili.com/x/web-interface/view?bvid={bvid}   # av 号用 ?aid={aid}
auth: none(公开)
timeout: 请求级 8s / 资源级 15s(既有会话口径);重试:无(收录幂等,失败即降级)
byte_cap: 512KB(经既有 get() 收口,GET-only,重定向 ≤5 跳)
response_shape:
  code: int            # 0=成功;-404=已删(→既有「链接已死」拒收);其余=回落通用抓取
  data:
    bvid: string
    title: string      # → 条目 title(补空缺)
    pic: string        # → cover;http:// 强制升 https://
    duration: int      # 秒 → duration
    desc: string       # → description;空白折叠+截 500(既有口径)
    owner: { name: string }  # → author
consumption_rule: 字段缺失容忍解码(可选键),形状大变=回落通用路径不崩
```

## Notes

- u2/u3 之间无边界(并行单元,DAG 已注明);注意 u2∥u3 并行时共同触碰 `Design.swift`(token 前缀 durationBadge*/play* 已隔离),Delivery Planning 留意合并顺序;
- MCP 对外面(8+2 工具)签名零变化,条目多两个可选 frontmatter 键对代理向后兼容(AgentManual 仅文档更新)。
