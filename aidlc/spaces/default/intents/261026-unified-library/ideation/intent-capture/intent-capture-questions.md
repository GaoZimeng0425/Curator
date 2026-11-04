# 意图捕获问题 — Curator 统一资料库

## Sources

- [desc] Initial description: "我越来越需要完善这个项目了, 我现在有太多的技术栈和产品以及设计图需要一个应用统一保存了"
- [scope] Workflow-selected scope: `feature`.

填写说明：在每个问题的 `[Answer]:` 后写选项字母（如 `A`；多选写 `A, C`），或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [产品] 这次最想解决的痛点是什么？

背景：Curator v0.1 目前是一个以产品/App 收藏为主的画廊（三源收录、状态打标、收件箱审阅）。你说"技术栈、产品以及设计图需要一个应用统一保存"——这句话背后最痛的点是什么？

A. 素材散落在书签、文件夹、聊天记录、笔记应用等各处，想集中收进 Curator 一个库
B. Curator 目前只能收产品/App，技术栈和设计图没地方放，内容类型太窄
C. 东西收进来了但组织和检索不够好，找的时候翻不到
D. 收录动作太麻烦，新素材懒得收，库里越来越空
E. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：集中散落素材）

## Q2. [产品] 第一版要统一保存的内容范围（可多选）

背景：你提到了技术栈、产品、设计图三类。除了 Curator 已有的产品/App 收藏，这次第一版还要覆盖哪些内容类型？

A. 技术栈记录（某个项目/产品用了什么语言、框架、工具的组合）
B. 设计图（截图、Figma 导出、灵感参考图等图片文件）
C. 文章/链接/网页剪藏
D. 代码片段
E. 无补充——覆盖好"技术栈、产品、设计图"三类即可
X. Other (please specify)

[Answer]: E（2026-10-26，Guide me 模式：无补充——三类足够）

## Q3. [产品] 这个统一资料库给谁用？

A. 只有我自己，纯个人工具
B. 我自己为主，未来可能把部分内容分享/导出给别人看
C. 计划做成可发布给别人用的产品
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：我自己为主，未来可能把部分内容分享/导出给别人看）

## Q4. [产品] 做到什么样算成功？

背景：成功标准最好是能观察到的信号，而不是笼统的"更好用"。

A. 新素材（技术栈/产品/设计图）几分钟内就能收进 Curator，之后都找得到
B. 做新项目/找参考时，第一反应是打开 Curator，而不是翻聊天记录或文件夹
C. 三类内容在同一个库里有序浏览、互相关联（比如产品详情里能看到它的技术栈和设计图）
D. 尚未明确，用起来顺手就行
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：新素材几分钟内就能收进 Curator，之后都找得到）

## Q5. [产品] 为什么现在推进？

A. 素材积累已经多到影响效率，痛点到了临界点
B. Curator v0.1 底子可用，正好在它之上扩展
C. 近期有具体场景驱动（如新项目要做技术选型、整理设计参考）
D. 尚未明确，只是想做
X. Other (please specify)

[Answer]: C（2026-10-26，Guide me 模式：近期有具体场景驱动，如新项目要做技术选型、整理设计参考）

## Q6. [产品] 除你之外还有相关方或需要同步的人吗？

背景：这会影响后面要不要考虑分享、导出、汇报节奏。

A. 不适用——只有我一个人，没有外部相关方
B. 有——朋友/同事会看或给意见（请在补充里说明是谁、各自关心什么）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：不适用——只有我一个人，没有外部相关方）

## Q7. [产品] 这次第一版明确不做什么？（可多选）

背景：流程范围已定为 feature（在现有 Curator 上做新能力）。这里确认的是产品层面第一版排除什么，避免摊子铺大。

A. 不做 iOS/多端，只做 macOS 单机
B. 不做云同步/多设备
C. 不做多人协作或对外分享
D. 不做 AI 自动整理/摘要
E. 无——没有要预先排除的
X. Other (please specify)

[Answer]: A, B, C（2026-10-26，Guide me 模式：不做 iOS/多端、不做云同步/多设备、不做多人协作或对外分享）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct

## Assumption Confirmation

以下假设出现在意图声明中，等待确认：

1. 设计图的来源形态（截图、本地图片文件、Figma 链接等）尚未确认，留待需求阶段澄清。[Q2]
2. 技术栈记录的形态（记录哪些信息、与产品条目如何关联）尚未确认，留待需求阶段澄清。[Q2]

A. Accept assumptions
B. Convert to follow-up questions

[Answer]: B. Convert to follow-up questions

## Q8. [产品] 设计图的来源形态有哪些？（可多选）

背景：设计图是三类内容之一，这里确认它以什么形态进来（影响后面需求与设计怎么定）。

A. 截图/屏幕捕捉（含从网上、聊天里截的参考图）
B. 本地图片文件（拖入或选择文件）
C. 设计工具链接（如 Figma/Sketch 文件或帧的链接）
D. 网页图片/网页链接
E. 尚未明确
X. Other (please specify)

[Answer]: A, B, D（2026-10-26，Guide me 模式：截图/屏幕捕捉、本地图片文件、网页图片/网页链接）

## Q9. [产品] 技术栈记录以什么形态存在？

背景：技术栈是三类内容之一，这里确认它怎么记、和产品条目的关系。

A. 独立条目——把"一套技术组合"本身当收藏对象（如某个开源项目用的 Swift + SwiftUI + Supabase），供选型参考
B. 挂在产品上——主要作为产品详情的一部分记录（这个产品用了什么技术）
C. 两者都要——既能独立收技术栈，也能与产品条目关联
D. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：独立条目——把一套技术组合本身当收藏对象，供选型参考）
