# 功能规格 — u3-inline-player

上游:需求 FR4(FR4.1-4.5)、故事 US4.1/US4.2(AC4.1.1-4.1.6/AC4.2.1-4.2.2)、精化线框 M2、契约 C2(经本阶段回签修订,见下)、ADR-002。
修订:v3(对抗评审两轮 2026-11-19)——C2 三态判定**契约回签**(仅 BV 形态可播);拒绝信号入钉桩枚举;导航策略对齐 MarkdownHTML 先例(link-activation 判别);五态去向全部钉死。

## 契约回签:C2 三态判定修订(本轮生效)

C2 原文「bvid(fromDirect:) != nil → 可播」与 av 形态(返回 "av<数字>" 非nil)冲突——**回签为**:`bvid(fromDirect:) 返回 BV 形态(hasPrefix "BV")→ 可播;返回 av 形态或 isShortLink → 退化;其它 → 不呈现`。同步项:contract-summary.md C2 段已修订;`BilibiliVideoLink.swift` 头注释的旧口径引用由 u3 代码生成步骤一并更正(记入其 source-manifest)。此修订与 AC4.2.1 字面的偏差一并显式化:

## 已记录偏差(AC4.2.1 av 播放;审计在案)

av 形态在播放路径无编排期换 bvid,站内播放必坏参数——av 存量与 b23 同归「在 B 站打开」退化态。不改已批 stories.md 原文;u3 检查点汇报。影响面:仅**收录功能上线前**以 av 直链收藏的条目(罕见旧形态;上线后新收录经 u1 一律 canonical 为 BV)。〔勘误 v3:早前审计注「新建条目全部 canonical」表述过强——新收录仅 B 站来源归 BV;非 B 站不受影响,原注按此理解〕

## Workflow W1: 播放区状态机(US4.1)

```
详情页渲染(item: WikiItem)
  ├─ 判定 videoSupport(from: item.url)(纯函数,五态起步):
  │   bvid(fromDirect:) 返回 BV 形态 → .playable(bvid) → cover 态
  │   返回 av 形态 或 isShortLink   → .degraded → 退化态
  │   其它(非 B 站/nil,含 ss/ep/live) → .hidden → 不呈现播放区
  ├─ cover 态(默认):16:9 = 远程封面(Kingfisher,失败退站点图标)+ 中央播放键(44pt);
  │   无 cover 字段 → 退化单行胶囊(「站内播放」),不占 16:9
  ├─ 点击播放键 → playing 态:原位换入 WKWebView(playerURL(bvid),autoplay 由 URL 参数承载)
  ├─ 导航策略(对齐 MarkdownHTML 先例的判别结构):
  │   主框架 link-activation 导航:首载 allow;后续 → 外部(http(s) 非 player.bilibili.com)cancel+系统浏览器;
  │   非 link-activation(重定向续载/站内跳转)且目标为 *.bilibili.com → allow(player.html 直链实测 200 零重定向,
  │   重定向分支为条件性风险预案,评审 Major-3)
  ├─ unavailable 判定(仅自 playing):输入=导航结果枚举,纯函数 shouldBecomeUnavailable:
  │   .didFail(error) / .timeout(初始阈值 10s 无 didCommit;计时器于 didCommit 或视图移除取消)
  │   /.httpRejected(200 但命中拒绝页信号——信号集构造期以真实样本校准〔A3 生效;OQ1 的「功能设计期校准」
  │   表述被 A3 取代,阈值与信号集在构造期标定,本规格钉通道与函数形状〕)
  │   /.normal → false
  └─ 卸载:item.id 变化或浮层收起(Esc)→ WebView 销毁停播(dismantle 钩子 stopLoading+配置归零),
      状态归零(下次进入从起步态重来)
```

<!-- Text fallback: 五态状态机 hidden/degraded/cover/playing/unavailable:BV 直链可播起步 cover;av/b23 退化;非 B 站隐藏。cover 零 WebView;点击→playing;导航=首载放行+外部 link-activation 交浏览器+bilibili 域重定向续载放行;unavailable 仅自 playing(didFail/超时/拒绝页信号,构造期校准);切条目/Esc 全态销毁。 -->

## Workflow W2: 存量兼容(US4.2)

- BV 直链存量 → 可播(实时解析不落盘);
- av/b23 存量 → 退化「在 B 站打开」(偏差见上;AC4.2.2 不变);
- 无 cover 可播条目:cover 退化胶囊;其 unavailable 形态 = 胶囊行内文案替换为「该视频不支持站内播放」+ 同款按钮(无封面可压暗)。

## 规则摘要

| 规则 | 一句话 | 溯源 |
|---|---|---|
| PR4.1 | 点击前零 WebView(懒加载) | ADR-002/AC4.1.1 |
| PR4.2 | 首载放行;外部 link-activation→系统浏览器;bilibili 域续载放行 | AC4.1.3/MarkdownHTML 先例 |
| PR4.3 | 切条目/Esc 销毁停播(dismantle stopLoading),状态归零 | AC4.1.4 |
| PR4.4 | unavailable 仅自 playing;判定纯函数(四输入:didFail/timeout/httpRejected/normal);阈值与信号集构造期校准 | AC4.1.5/A3 |
| PR4.5 | unavailable/degraded 的「在 B 站打开」只开浏览器,**均不变态** | AC4.1.5 |
| PR4.6 | 播放键键盘可达;44pt 触达 | AC4.1.6/NFR5 |
| PR4.7 | 仅 BV 直链可播;av/b23→退化;非 B 站(含 ss/ep/live)→隐藏 | C2 回签版/偏差记录 |
| PR4.8 | WebView JS 开、nonPersistent、独立实例 | T8/ADR-002 |

## 状态机(mermaid)

```mermaid
stateDiagram-v2
    [*] --> hidden: 非B站(ss/ep/live/其它)/无url
    [*] --> degraded: b23短链或av形态
    [*] --> cover: BV直链(无cover则退化胶囊)
    cover --> playing: 点击播放键
    playing --> unavailable: didFail/timeout/httpRejected(纯函数判定)
    note right of unavailable
        「在B站打开」=开浏览器,保持unavailable
    end note
    note right of degraded
        点击=打开原链(浏览器),保持degraded
    end note
    cover --> [*]: 切条目/Esc
    playing --> [*]: 切条目/Esc(销毁停播)
    unavailable --> [*]: 切条目/Esc
    degraded --> [*]: 切条目/Esc
```

## 契约测试钉桩面(同批交付,不执行)

- `videoSupport(from:)` 值驱动:BV 直链/av 形态/b23/ss 番剧页/live/非 B 站/nil(评审 Minor-2 样本);
- `shouldBecomeUnavailable(outcome:)` 四输入值驱动(didFail/timeout/httpRejected/normal);
- `allowsMainFrameNavigation(navigation:isFirstLoad:)` 纯函数(对齐先例判别:link-activation×目标域矩阵)——评审 Major-3 的可测化;
- playerURL 构造已在 u1 测试覆盖(不重复)。
