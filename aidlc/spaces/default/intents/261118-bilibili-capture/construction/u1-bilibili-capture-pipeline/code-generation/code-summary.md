# 代码生成总结 — u1-bilibili-capture-pipeline

日期:2026-11-19。执行依据:code-generation-plan.md(8 步全勾);测试契约 custom(写而不跑)。

## 做了什么

按计划 8 步交付 B 站收录管线(识别归一 → 短链解析 → API 补全 → canonical 二段判重 → 字段落盘 → 手册更新),全部改动收在计划列名的 10 个文件内(6 应用源码 + 4 测试):

| 文件 | 变更 | 要点 |
|---|---|---|
| `Curator/Capture/BilibiliVideoLink.swift` | 新建 | 契约 C2 四静态函数(`bvid(fromDirect:)`/`isShortLink`/`playerURL`/`canonicalURL`),nonisolated enum,零网络零状态;BV 定长校验(BV+10 位 [0-9A-Za-z])、av 折叠「av<数字>」、b23/番剧/live/非 B 站排除(BR1.1/FR1.4) |
| `Curator/Wiki/WikiItem.swift` | 修改 | 增 `author: String?`、`duration: Int?`(init 默认 nil,插在 cover 之后)+ 派生 `durationLabel`(mm:ss / h:mm:ss,非正或 nil → nil)(契约 C1/FR2.3/FR5.1) |
| `Curator/Wiki/FrontmatterCodec.swift` | 修改 | encode(cover 后、combo 前插 author/duration)、knownOrder、decode(Int 容忍)三处同步(契约 C1) |
| `Curator/Capture/MetadataFetcher.swift` | 修改 | B 站分支:识别路由 → `resolveRedirectURL()`(getOnce/redirectTarget 同原语、≤5 跳、4KB 封顶、bodyTooLarge 即得最终 URL)→ view API 单次 GET(512KB,经 get() 收口,键 bvid/aid 分流)→ `bilibiliMetadata(fromJSON:)` 纯解码(code==-404 → 抛 httpStatus(404);其它失败 → nil 回落通用);pic http→https、协议相对/非 http(s) → nil(NFR-S2);desc 复用抽出的 `HeadMetadataParser.collapseAndCap`(空白折叠+截 500 同口径);site=bilibili.com、favicon 沿既有独立降级(站点根);`FetchedMetadata` 扩 canonicalURL/coverURL/durationSeconds/ownerName 四字段(默认 nil,既有调用点零变化) |
| `Curator/Wiki/WikiCaptureService.swift` | 修改 | `submit` .url 分支:抓取后经新私有方法 `canonicalReroute` 做 BR3.1——canonical 派生 key ≠ 原始 key 时以 canonical 重派生 id 二段判重(命中 → .existing);新建条目 item.url=canonical、id 由 canonical 派生;cover/author/description 补空缺(显式优先,AC2.1.4/BR2.2);favicon 落缓存改按 canonical 域名归档(呈现层按 item.url 查图标)。非 B 站路径(canonicalURL=nil)零动作,既有单段判重原样保留(AC3.1.3/BR0.1) |
| `Curator/MCP/AgentManual.swift` | 修改 | 「修改/补字段的约定」增 author/duration 与 B 站自动规范化说明(FR6.2/AC6.1.2),提醒 agent 不要把 url 改写回短链形态 |
| `CuratorTests/BilibiliVideoLinkTests.swift` | 新建 | 14 用例:识别表 8(含大小写/尾斜杠/query/番剧/live/冒名 host)+ 构造 3(canonical/playerURL/av 不换算文档性断言)+ 时长格式 3 |
| `CuratorTests/MetadataFetcherBilibiliTests.swift` | 新建 | 7 用例:内联 fixture 驱动纯解码(code0 全字段/-404→404/其它 code→nil/缺键容忍与必需键拒绝/http 升 https/协议相对与 data: 置 nil/超长截 500) |
| `CuratorTests/WikiCaptureServiceBilibiliTests.swift` | 新建 | 6 用例:桩 fetcher(MetadataFetching 协议)+ 临时目录库(b23→BV 判重 existing/原始未命中 canonical 命中/两段皆新 id·url 由 canonical 派生+五字段/显式 title·cover 不被覆盖/番剧走通用/短链失败保留原 URL) |
| `CuratorTests/WikiFrontmatterCodecTests.swift` | 修改 | 增 `WikiFrontmatterVideoFieldTests` 2 用例:author/duration roundtrip(键序 cover<author<duration<combo 断言)+ 旧档缺键/非数字 duration 解 nil |

## 关键决策

1. **短链解析变体独立于 get() 家族但同一审计面**(BR1.2,2026-11-19 R-01 修订后现行实现):`resolveRedirectURL` 直接 `session.bytes` 小封顶 GET(同会话工厂、GET 显式钉死),终态地址一律取自响应对象 `http.url`——生产无 delegate 会话在单 task 内自动跟完 3xx,回调直接是「200+最终 URL」;手动 3xx 形态(系统交回调用方)沿 `redirectTarget`/Location 逐跳兜底(≤5 跳);正文消费到 4KB 即 break,超限在这里不是错误。为什么不复用 get()/getOnce():它们的超限上抛路径丢弃响应对象,而「地址」恰在响应上(NFR-S1 措辞已同步为「GET 原语族」)。
2. **传输层失败与业务失败分流**(BR2.1 exception):view API 的 HTTP 传输失败(含 HTTP 层 404)→ 回落通用抓取;只有响应体 `code==-404` 映射的 `httpStatus(404)` 上抛拒收——「视频已删」是信封语义,不是传输语义;若页面真死,通用路径的 404 仍会走到既有拒收。
3. **解码设计为纯静态函数 `bilibiliMetadata(fromJSON:)`**:契约测试直接喂内联 fixture 零出网(unit-test-instructions 桩约定);隔离口径沿 `readmeMarkdown` 先例随宿主类 MainActor 默认隔离,解码形状(`BilibiliVideoInfo`/envelope)按 `GitHubRepoDetection` 先例放文件作用域显式 nonisolated。
4. **canonical 落盘口径**(BR3.1):`item.url` 无条件落 canonical(同键时 id 不变,仅规范化);二段判重只在 canonical key ≠ 原始 key 时发生(同键已查过)。抽出 `canonicalReroute` 私有方法既隔离决策又把 `submit()` 圈复杂度压回 error 阈值内(swiftlint cyclomatic_complexity 22→20,0 error)。
5. **description 同口径靠共享代码**:`HeadMetadataParser.descriptionFrom` 的折叠+截断逻辑抽出 `collapseAndCap`,og:description 与 B 站 desc 共用(FR2.6),行为逐字等价,防两处分叉。
6. **favicon 归档域名跟随条目**:B 站条目 url=canonical,呈现层按 item.url 的 host 查 LogoStore,故 favicon 落缓存改为优先 canonical 域名(www.bilibili.com),b23/m 提交不再存错桶。
7. **`FetchedMetadata.faviconData` 由 let 改 var**:唯一目的是 B 站分支在纯解码后独立补 favicon(既有独立降级口径);其余路径仍只在 init 赋值。

## 编译结果(验证线,2026-11-19)

- `xcodegen generate`:新文件入工程 ✓
- `xcodebuild build -project Curator.xcodeproj -scheme Curator -destination 'platform=macOS'`:**BUILD SUCCEEDED** ✓
- `xcodebuild build-for-testing`(同参):**TEST BUILD SUCCEEDED**(只编译测试 bundle,不执行任何测试)✓
- `swiftformat --lint .`:0 违规 ✓;`swiftlint lint`:0 error(存量 warning 口径不变;新增 warning:`FrontmatterCodec.encode` 复杂度 11、`WikiCaptureService.submit` 20、`MetadataFetcher.swift` 文件长度 678——均为 warning 级,与 DailyReportParser 等存量同档,不为 lint 重写结构)
- 测试**未执行**(AGENTS.md 2026-11-12 铁律;执行命令留档 unit-test-instructions.md,收口用户点名/发布门)

## 编译问题与解法(过程记录)

1. nonisolated 静态纯函数引用了文件内隐式 MainActor 的 `String.nonEmpty` 扩展与 `FetchedMetadata` → 3 处隔离错误;按 `readmeMarkdown` 先例撤掉 nonisolated 标记(随宿主类 MainActor),解码形状移文件作用域,测试类标 @MainActor。
2. 测试类方法默认参数引用 `Self.canonicalBV` → covariant Self 不可作默认参数;常量移文件作用域。
3. swiftformat 自定义规则(noForceUnwrapInTests/repeatedGuard/blankLinesAroundMark)自动修复:`URL(...)!` → `try XCTUnwrap(...)`,连续同体 guard 合并,MARK 空行;修后重编译通过。
4. `submit()` 圈复杂度 22 超 swiftlint error 阈值 20 → 抽 `canonicalReroute` 私有方法(见关键决策 4)。

## 留给评审的注意点

- favicon 归档域名跟随 canonical 的改动(决策 6)是 B 站条目呈现正确的必要耦合,但它触碰了既有 favicon 落缓存行的取值口径(仅 B 站路径受影响,非 B 站 `?? url.host` 兜底原值)——评审可重点看这一行的等价性。
- `HeadMetadataParser.descriptionFrom` 做了等价重构(抽 `collapseAndCap`),存量 MetadataFetcherTests 的 description 断言将在发布门覆盖它。
- 存量 b23 条目与 canonical 条目的历史重复为已接受风险(AC3.1.4),本单元不做回填。

## 对抗评审修复(2026-11-19,3 条打回)

1. **Major · 短链解析双形态(MetadataFetcher.swift `resolveRedirectURL` 重写)**:旧实现假设 3xx 交回调用方手动跟跳——生产无 delegate 的 URLSession 在单 task 内自动跟随重定向,回调直接收到 200+最终 URL,旧代码把「发起 URL」(原始 b23)当「最终地址」返回,canonical 整链丢失;超限上抛路径(get/getOnce 的 bodyTooLarge)还会把携带最终地址的响应对象一并丢弃。重写后:小封顶 GET(同会话工厂、GET 显式钉死),终态地址一律取自响应对象 `http.url`(自动跟跳形态的最终 URL);手动形态兜底沿 `redirectTarget`/Location 逐跳(≤5 跳);正文消费到 4KB 即 break,超限在这里不是错误。补盲区测试:`MetadataFetcherBilibiliTests.swift` 新增 `BilibiliShortLinkResolutionTests`(URLProtocol 桩)双用例——形态一生产自动跟跳(302 由系统内跳,视频页 8KB 大正文钉「封顶即止但地址不丢」)、形态二 `NoAutoRedirectDelegate`(completionHandler(nil)=3xx 交回调用方)手动逐跳;两形态断言同一条物理请求链(b23→视频页→view API→favicon)与同一 canonical 结果。
2. **Minor · 信封成功口径(`bilibiliMetadata(fromJSON:)`)**:缺 code 字段、或 code!=0 但带残缺 data 的风控信封不再当成功——guard 改为 `envelope.code == 0` 前置(BR2.1「code==0 且 title 非空」);fixture 的 code 参数改 `Int?`,缺字段形态用例补入 `testOtherNonZeroCodeReturnsNilForGenericFallback`。
3. **Minor · NFR-S1 措辞(选措辞修)**:Major 修法本身要求短链变体保留响应对象(get() 的上抛路径做不到),故把 `security-requirements.md` NFR-S1 修订为「经 MetadataFetcher 的 GET 原语族(get()/getOnce()/resolveRedirectURL 同一审计面)收口」并附修订缘由;`functional-spec.md` W1 的 BR1.2 行同步一句(双形态取响应对象上的最终地址)。代码侧 `bilibiliViewAPIURL` 移为文件作用域 `private nonisolated` 纯函数(零实例依赖,顺带把宿主类体压回 type_body_length 阈值内)。

**修复后验证线(2026-11-19)**:`xcodebuild build` ✓、`build-for-testing` ✓(测试仍未执行);`swiftformat --lint` 0 违规;`swiftlint` 0 error,本批新增代码零 warning(URLProtocol override 的 `static_over_final_class` 为框架结构性误报,新桩以 `swiftlint:disable:next` 精准豁免,存量 MetadataFetcherTests 同款未豁免属历史噪音);MetadataFetcher.swift 的 file_length warning 条目为上批已记录同款(678→698,数字变化非新类别)。计划 8 步勾选状态保持不变。

## 第 2 轮复审修复(2026-11-19,N-01 测试钉法 + N-02 文档矛盾)

1. **N-01 · 「自动跟跳」用例钉法修正(功能面 R-01/R-02/R-03 已 Fixed,实现零改动)**:第 1 轮的形态一用例实际未走自动跟跳——URLProtocol 桩+无 delegate 会话下 302 不会自动跟跳,两用例同走手动路径,「终态取 http.url」分支零回归保护。修正:桩对 b23 请求直接回「200 终态响应且 response.url=视频页」(模拟生产自动跟跳后的单次终态回调),断言 canonical 由该地址派生、且全程仅 b23→view API→favicon **三条**物理 GET(视频页无物理请求=地址确来自响应对象;回退取发起 URL 时 canonical 消失、断言必红);手动形态用例保留 NoAutoRedirectDelegate 逐跳钉法(四条物理 GET,Location 物理可达)。测试文件头/MARK/用例名与注释、unit-test-instructions.md、traceability FR1.2 行的「双形态」声称文本同步改为实际钉法。
2. **N-02 · 文档矛盾**:「关键决策 1」更新为现行实现(见上节,消除修复前旧描述:getOnce 自绕环/bodyTooLarge 即返 currentURL)。

**第 2 轮验证线(2026-11-19)**:`xcodebuild build` ✓、`build-for-testing` ✓(测试仍未执行);`swiftformat --lint` 0 违规;`swiftlint` 0 error/零新 warning。计划勾选状态保持。
