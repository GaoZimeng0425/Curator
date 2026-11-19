# 实体设计 — u1-bilibili-capture-pipeline

上游:契约 `inception/contract-design/contract-summary.md`(C1/C2/C3 为准绳)、组件目录、需求 FR1/FR2/FR3/FR6。

## Entities(源真相)

```yaml
entities:
  - name: BilibiliVideoRef
    owner: BilibiliVideoLink
    identifier: bvid
    attributes:
      - { name: bvid, type: String?, validation: "BV+10位[0-9A-Za-z];av 形态存 aid" }
      - { name: aid, type: Int?, validation: "av+数字;直链可静态解" }
      - { name: canonicalURL, type: URL?, validation: "https://www.bilibili.com/video/<bvid>" }
      - { name: playerURL, type: URL?, validation: "player.bilibili.com/player.html?bvid=…&autoplay=1&danmaku=0&high_quality=1" }
    notes: 纯值,编排期由四个静态函数构造(契约 C2);短链解析前 bvid/canonicalURL 均为 nil

  - name: BilibiliVideoInfo
    owner: MetadataFetcher(B 站分支)
    identifier: bvid
    attributes:
      - { name: bvid, type: String, validation: "非空;响应回填" }
      - { name: title, type: String, validation: "非空;失败即整体回落" }
      - { name: coverURL, type: URL?, validation: "http(s);落盘前强制升 https" }
      - { name: durationSeconds, type: Int?, validation: ">0;秒" }
      - { name: ownerName, type: String?, validation: "空白折叠" }
      - { name: description, type: String?, validation: "空白折叠,截 500 字符(既有口径)" }
      - { name: canonicalURL, type: URL, validation: "由响应 bvid 构造" }
    notes: API 响应 data 段的解码形状;缺键容忍(code!=0 或 title 空 → 整体视为失败回落)

  - name: FetchedMetadata(扩展,既有)
    owner: MetadataFetcher
    identifier: (结构体,无独立 id)
    attributes:
      - { name: canonicalURL, type: String?, validation: "仅 B 站分支非 nil" }
      - { name: coverURL, type: String?, validation: "https 绝对地址" }
      - { name: durationSeconds, type: Int?, validation: "秒;仅 B 站分支" }
      - { name: ownerName, type: String?, validation: "仅 B 站分支" }
      - { name: title/siteName/faviconData/description/body, type: 既有, validation: 既有 }

  - name: WikiItem(扩展,既有)
    owner: WikiItem
    identifier: id
    attributes:
      - { name: author, type: String?, validation: "可选;frontmatter author;缺省 nil" }
      - { name: duration, type: Int?, validation: "可选;秒;frontmatter duration;缺省 nil" }
      - { name: durationLabel, type: String?(派生), validation: "mm:ss / h:mm:ss;duration nil 则 nil" }
    notes: frontmatter 键序=cover 之后、combo 之前插入 author、duration(契约 C1)
```

## 关系

- BilibiliVideoInfo --解码自--> C3 API 响应;--映射为--> FetchedMetadata:title/description 走既有字段,coverURL/durationSeconds/ownerName/canonicalURL 走扩展字段;
- FetchedMetadata --编排补空缺--> WikiItem(author/duration/cover/description/url=canonicalURL,新建 id 由 canonicalURL 派生,见 BR3.1)。

## 与契约的对应

本文件形状与契约 C1(字段/键序)、C2(四函数/三态)、C3(响应形状/失败语义)逐条同源;冲突时以契约为准并回契约阶段重签。
