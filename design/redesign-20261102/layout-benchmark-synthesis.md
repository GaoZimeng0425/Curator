# 竞品布局基准综合(2026-11-03)

数据来源:`competitor-layouts.md`(调研员,事实+来源)+ 8 张真实截图的视觉模型逐张结构提取(Raindrop/Eagle/Anybox/GoodLinks/Are.na/mymind;GoodLinks 商店图为插画,实用 MacStories 2020 实拍;mymind 官方图为营销图,实用三方截图库实拍)。Zotero 用官方文档文字(三窗格描述明确)。

## 一、六产品布局一览(视觉核实过)

| 产品 | 导航结构 | 内容区 | 详情形态 | 密度 |
|---|---|---|---|---|
| Raindrop.io | 左侧栏(~35-40%):嵌套合集 + **Filters 区**(Favorites/Articles/Images/Videos…带计数) | 卡片网格;默认列表,每合集可切 Grid/Headlines/Masonry/Moodboard/List;搜索在内容区顶部 | 卡片内联预览 | 中 |
| Eagle | **三栏**:左 18%(文件夹树+Smart Folder+标签组)/ 中 60% / 右 Inspector 22% | 等宽网格、大缩略图近乎满卡、无文字;顶栏**缩放滑杆**;选中蓝描边 | **右侧常驻 Inspector**:大图+色板+标题/备注/URL 可编辑+标签胶囊+属性 | 中偏松 |
| Anybox | 左侧栏(~22-24%):Today/All/Starred/Untagged → **Kinds 组**(Link/Note/Image/File)→ Smart Lists → Tags | Cards/List/Icons 分段切换;行=圆角图标+标题+域名 | info 按钮 | 松 |
| GoodLinks | **三栏** 15/20/65:标签侧栏 / 列表 / **阅读栏占 65%** | 列表行=favicon+标题+摘要+域名+标签 | 第三栏即阅读视图(正文排版) | 中高 |
| Are.na | **无侧栏**:channel 页=顶部标题区+全宽 block 网格 | 4 列规则网格,文图混排,block 下小字标注 | 点 block 跳转 | 高 |
| mymind | **无导航**:左缘极窄图标栏+右上文字导航+**巨型搜索当主标题** | 无边框自由排布内容墙(AI 自动) | 浮层编辑 | 极低 |
| (Zotero) | 三窗格:合集+底部 tag selector / 列表 / 右 pane 选中即显元数据 | 列表 | 右 pane,选中即显非浮层 | 中高 |

## 二、Curator 当前布局的三个「离群点」

对照六产品,Curator v5 布局有三处与全行业范式相悖——大概率就是「看着不舒服」的来源:

1. **内容类型当侧栏第一组织轴**(五类分区占侧栏主体)。六个产品没有一个把类型当主轴:Raindrop 把类型放在侧栏 Filters 区(次级),Anybox 放 Kinds 组(排在 All/Starred 之后),Eagle/GoodLinks/Are.na 用用户自己的组织(文件夹/标签/频道)。**类型 everywhere 是次级筛选,不是分区**。且 Curator 工具栏里已有类型筛选(S1 走查也标了双路径冲突)。
2. **模态 sheet 当详情主形态**。库类产品没人这么做:Eagle=右侧常驻 Inspector(就地编辑标签/备注),GoodLinks=阅读栏占 65%,Zotero=选中即显右 pane,Raindrop=内联预览。模态=每看一条打断一次画廊——五类混合内容的浏览型应用里这是最大结构不适源。
3. **单一卡片形态打五类**。Eagle(缩略图满卡+缩放滑杆)、Raindrop/Anybox(多视图按内容切换)。Curator 的 36pt 方片+两行文字卡片对链接类合适,对设计图/视频太文字化(瀑布流只补救了设计图分区)。

## 三、范式结论(对 A/B 的含义)

- 证据支持的结构 ≈ **「B 的骨架 + 侧栏内容重排」的混合体**:左栏保留但内容换成 All/最近 7 天/Starred/Untagged/Trash + Tags(带计数)+ Kinds 小组(类型降级为筛选);画廊主区;**右侧非模态检查器**。这同时是 Eagle/Anybox/GoodLinks/Zotero 四家验证过的骨架。
- B 方向(顶部范围芯片+检查器)与基准的差异只在「类型放顶栏芯片」——没有先例,但有 Raindrop/Anybox「类型=筛选」的语义支持,属可试变体;求稳就放侧栏 Kinds 组。
- A 方向保留了离群点 1 和 2(结构不动),基准数据说明它治标(视觉)不治本(结构不适)。
- 顺手可抄的细节:侧栏处处带计数(全行业一致)、Eagle 缩放滑杆、Raindrop 按分区记忆视图模式、Anybox 底部 + 按钮。

## 四、诚实边界

- GoodLinks 用的是 2020 实拍(现版 UI 可能微调);mymind 用三方实拍(官网全是营销图)。
- Are.na 登录后首页、Raindrop/Anybox 桌面端详情形态无官方来源覆盖(competitor-layouts.md 标 [未确认])。
- 视觉提取由视觉模型完成,比例为主观估计(±5%)。
