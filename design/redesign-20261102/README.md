# Curator UI/UX 重设计交付(2026-11-02 起 · 2026-11-03 骨架 v2 重制)

DESIGN.md v5 之上的全面走查 + 两方向重设计提案。**只产设计物,未改任何 Swift 源码。**

## 文件索引

| 文件 | 内容 |
|---|---|
| [findings.md](findings.md) | 走查发现:24 条可用性问题(U1-U24,按 S0-S2 分级)+ 11 条视觉问题(V1-V11),全部带 file:line 或截图证据;附 DESIGN.md 实现差距表 |
| [spec.md](spec.md) | **两方向 DESIGN SPECIFICATION v2(2026-11-03 骨架重制版,先于代码冻结)**:§0.5 骨架 v2 决议(六条 + 用户裁决时间线 + 视觉评审整改①-⑥)+ Scene/Purpose/Aesthetic/Color/Typography/Layout 全字段 + 品牌豁免登记(SF Pro/琥珀唯一/类型色三处)+ 对比度实测 + 自检口径 |
| [tokens.css](tokens.css) | 设计 tokens(CSS 变量)v8:品牌层(类型五色/琥珀/状态四色)+ 双皮肤中性面(`data-skin="a"` 暖/Luxury、`"b"` 冷/Industrial)+ **骨架 v2 结构 tokens**(工具栏/状态栏/侧栏/列表栏宽/行高/浮窗宽)+ 4.5:1 达标文字梯度 + 焦点/选区/滚动条/占位基线 |
| [direction-a/index.html](direction-a/index.html) | **方向 A「策展档案馆」(Luxury/refined)骨架 v2 原型**:侧栏三分组(资料库→标签→类型 Kinds)+ 工具栏五件套(搜索/卡片·列表·瀑布/排序/筛选/＋收录)+ 详情随视图走(卡片/瀑布=居中浮窗,列表=Mail 式三栏右栏)+ 底部状态栏;交互全可点(视图切换/过滤/状态写回/标签增删/键盘流);hash 直达 `#gallery` `#list` `#design` `#capture` `#insp`;浅深主题 |
| [direction-b/index.html](direction-b/index.html) | **方向 B「管制台」(Industrial/utilitarian)骨架 v2 原型**(同一骨架,仪器语言:SF Mono 读数/LED 状态灯仅三合法位/结构描边;收录=右上 NSPanel,组合 chips 带排序把手 + 「连续」开关;同五路由 + 主题) |
| [wireframe-hybrid.html](wireframe-hybrid.html) | 灰阶线稿(骨架 v2 的结构真相,用户逐轮反馈定稿;只读) |
| [competitor-layouts.md](competitor-layouts.md) | 六竞品布局基准(Raycast/Raindrop/Anybox/Reeder/Paprika/Things) |
| [layout-benchmark-synthesis.md](layout-benchmark-synthesis.md) | 基准综合:三个离群点与骨架 v2 的对应决策 |
| [implementation-checklist.md](implementation-checklist.md) | 落地改动清单:P0/P1/P2 共 29 条 + 方向 B 独有 6 条,逐条映射组件文件、标注 纯视觉/涉及行为 |
| screenshots/ | 现网 0.1.0 取证截图 ×6(浅/深 × 主画廊/详情 sheet/收录面板) |
| verify/ | 各阶段验证截图(v1 原型 + 线稿) |

## 两方向一句话(骨架 v2)

- **A · 策展档案馆(Luxury/refined)**:同一骨架 v2 的「安静浏览」性格——暖纸中性面、发丝分割线、22px Light 大标题(下 10px 呼吸)、琥珀聚光;卡片/瀑布点开居中浮窗,列表是 44px 发丝线行的 Mail 三栏;收录是居中 480 面板。
- **B · 管制台(Industrial/utilitarian)**:同一骨架 v2 的「每天开着的工作台」性格——冷石墨、结构描边、全大写宽距 micro 标签、SF Mono 读出、LED 状态灯(仅列表行右缘/状态分段/详情卡角);列表是 34px 紧凑读出行,收录是右上非激活 NSPanel(组合把手 + 连续开关)。

## 骨架 v2 六决议速览(详 spec.md §0.5)

1. 侧栏三分组:资料库(全部/最近 7 天/星标/未打标)→ 标签(高频+全部标签)→ 类型 Kinds(五类带计数);**类型是筛选不是分区**
2. 工具栏:搜索 / 视图分段(卡片·列表·瀑布)/ 排序 / 筛选 / ＋收录 ⌘⇧C
3. 详情形态随视图走:卡片与瀑布 = 居中浮窗(Esc/遮罩/✕ 关);列表 = Mail 式三栏固定右栏;两形态共用同一份详情 DOM
4. 卡片 = 多类型混排(文字/缩略图/视频卡);瀑布 = 设计图瀑布流
5. 底部状态栏:计数 + 键盘提示(⌘1 卡片 · ⌘2 列表)
6. 交互可点 + hash 五路由(#gallery/#list/#design/#capture/#insp)

## 建议路径

P0(7 条,主工作流断链)无论选哪个方向都必须先做;A 的 P1/P2 可不改架构直接落地;B 在 P0 之后作为一次结构性迭代。骨架 v2 的结构改动(侧栏三分组/详情双形态/状态栏)落地时以 spec.md §0.5 为准。
