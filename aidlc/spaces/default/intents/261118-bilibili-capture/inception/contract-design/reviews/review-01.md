## Review

**Date:** 2026-11-18T13:27:20Z

**Verdict:** NOT-READY

**Reviewer:** aidlc-architecture-reviewer-agent

**Iteration:** 1

**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P2 | contract-summary.md C1 yaml 块(known_order_suffix) | 键序口径自相矛盾:正文与注释说「新增于 cover 之后」,键名 known_order_suffix 又读作追加 knownOrder 末尾;实际 FrontmatterCodec 既有键序 cover 之后是 combo、note(FrontmatterCodec.swift encode 写序与 decode knownOrder 一致),两种读法产出不同文件形状,encode/knownOrder/decode 三处同步会各猜各的 | 钉完整键序(如 …, cover, author, duration, combo, note, …)并统一措辞消除 suffix 歧义 | New |
| R-02 | P2 | contract-summary.md C2 swift 块 | BilibiliVideoRef 形状未定义且三态语义不完整:契约注明 b23.tv 任意路径「命中」(非 nil),但短链静态解不出 bvid,u3 无从区分「bvid 已知可播/短链退化为在 B 站打开/非 B 站回落」三态;且 components.md 把 playerURL 记为 BilibiliVideoRef 属性(VideoRef → playerURL 构造),契约钉为独立静态函数 playerURL(bvid:),两处口径不一 | 在 C2 补 BilibiliVideoRef 字段形状与 b23 输入下的返回形态(如 bvid: String? 或明确分流规则),并与 components.md 对齐 playerURL 归属(属性或函数二选一) | New |
| R-03 | P3 | contract-summary.md C2 段 | C2 无版本/破坏性变更策略(C1 已写、C3 有「形状大变=回落」防御口径,C2 缺失) | 补一句:同进程同批交付、签名变更即 u1/u3 同批改的口径 | New |
| R-04 | P3 | contract-summary.md C3 段 | b23 短链解析仅写「重定向 ≤5 跳」,字节封顶无具体值(FR1.2「小字节封顶」亦无数字;view 接口已给 512KB) | 钉短链解析封顶数值,或显式声明留构造阶段定值 | New |
| R-05 | P3 | contract-summary.md Notes(u2∥u3 无边界) | u2∥u3 无调用/数据边界属实,但两单元并行均追加 Design.swift(durationBadge* 与 play* 前缀已由 components.md 隔离)——存在共享文件写点 | Delivery Planning 留意两单元对 Design.swift 的合并顺序,或约定先合者基准 | New |

### 核验记录(advisory 依据,HEAD d61cc06)

- 边界覆盖:DAG 仅 u1→u2、u1→u3 两条边,C1/C2 全覆盖;u2∥u3 无调用/数据边界属实(见上 P3 共享文件注)。
- 「无对外暴露新 API」成立:CodeKB api-documentation.md 现役 MCP 工具 10 个(契约写 8+2),本意图零签名变化;frontmatter 新增可选键对 `get` 返回的原始 markdown 向后兼容。
- C1 兼容口径与 Curator/Wiki/FrontmatterCodec.swift 实测一致:旧档缺键解码为 nil(knownSet 未含即不入 values)、未知键整段 FrontmatterExtra 原样回写;WikiItem 无 author/duration 重名冲突。
- C3 超时/收口口径与 Curator/Capture/MetadataFetcher.swift 一致:请求级 8s/资源级 15s(:93-94)、GET-only(:248)、重定向 ≤5 跳(:74)、get(url, cap:) 收口支持新 512KB 常量;-404 拒收与既有 httpStatus 404/410「链接已死」口径同构。
- C3 失败语义与 FR2.5 及 feasibility-assessment.md 降级矩阵逐条一致;C2 失败语义引用 AC4.2.2 属实(stories.md:65)。
