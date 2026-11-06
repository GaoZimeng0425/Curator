# 同类产品「分组/组织模型」调研

调研日期:2026-11-04。调研员产出,只含事实与来源;§3 的选项评估维度为任务要求的对照分析,不构成方案裁决。
与 `redesign-20261102/competitor-layouts.md`(UI 布局维度)互补,本文只覆盖**组织维度**:组织原语、归位流程、治理手段、agent/LLM 整理。
来源梯级:[官方原文] = 官方站点/帮助文档原文,本文撰写时经 curl/WebFetch 拉取核实;[三方] = 第三方文章/评测;[未查到] = 未能核实。

---

## §1 每产品组织模型一览表

| 产品 | 组织原语 | 收进来之后怎么归位 | 分组长了怎么治理 | 一句话对照 Curator |
|---|---|---|---|---|
| **Raindrop.io** | Collection(树状嵌套,**单归属**)+ 标签(**多归属**)+ Filters(动态筛选:标签/属性/类型/日期/坏链/重复) | 内置收件箱 **Unsorted**:不选就落这里,事后拖拽/批量 Move;浏览器扩展保存时可选 "✦ AI suggested collections"(按页面内容建议归属) | 多选 collection **Merge**;按名重排;一键删除全部空 collection;Broken links / Duplicates 体检(Pro);搜索操作符(`#tag` `type:` `match:OR`) | 组织分工最清晰的一家:树管归属、标签管横切、Filters 管临时视角;双轴+inbox 流水线可直接参照 |
| **Eagle** | 文件夹(嵌套、彩色、单归属;Alt+拖=复制进第二文件夹实现"多夹")+ Smart Folder(按名称/标签/颜色/格式的条件筛选,可设 "Folders Null" 专抓未归档)+ 标签/标签组(Eagle 4 侧栏 tag groups) | 手动拖拽为主(F 键菜单快速归类、Shift+D 重复上次);文件夹级 **Auto Tagging**:开启后每次有图加入该夹自动打标签;Eagle 5 "AI Action" 导入即 auto-name/auto-tag/auto-sort(用户定规则,AI 执行) | 批量建夹/批量建标签;Copy Tags;Eagle Skill/MCP 可 "My tags are a mess. Fix them."(扫同义词/拼写错误/低使用率→给合并/删除/分组方案→确认执行)、文件夹结构重组 | 与 Curator 同为素材库形态;文件夹→标签联动(Auto Tagging)是低成本半自动归位先例 |
| **Anybox** | **嵌套标签**(层级组织主力,"Tags can be nested to create a hierarchical organization system")+ 文件夹 + Smart Lists(按 Kind/Tags/Date added 等属性自动成列) | 保存时即打标(菜单栏 Quick Save 一步存+标);Smart List 按条件自动归集;**无 inbox**(Stash Box 是剪贴板暂存,非待整理收件箱) | 标签拖拽/右键重组嵌套;标签可配图标/颜色/自动归档类型 | 层级靠嵌套标签而非文件夹的路线;其 MCP 用路径名 `Work/Reading` 表示嵌套,agent 寻址简单 |
| **GoodLinks** | 标签(**多归属**,1.8.5 起支持嵌套)+ 星标 + 阅读状态(unread/read/archived);**无文件夹** | 保存时 share sheet 选标签(Quick Save 模式);状态流(unread→read→archive)驱动回顾,未读即天然 inbox | 2.0 重做标签 UI(标签可含空格、按最近使用排序);整库可导出 Markdown | 证明"标签+状态"不带文件夹也撑得起个人库;但多分组愿景下横切有余、纵深不足 |
| **mymind** | **零手动组织**:无文件夹、无手动标签("Folders are dead");Smart Spaces(规则/保存搜索式自动分区,"auto-sort what you save, on your terms")+ Top of Mind 置顶 + 双链 + Serendipity 旧藏重浮现 | 全自动,无归位步骤("You don't need to file it, label or even tag it. It's all magically organized") | 治理=不治理:Smart Spaces 规则可调,其余交给联想搜索(按颜色/关键词/品牌/日期) | "agent 全自动"路线的天花板参照:检索强但**没有可巡览的树**,与「目录即知识组织」愿景相反 |
| **Zotero** | Collections(**多归属**,"more like music playlists than folders";可嵌套)+ tags(**可移植**,"Tags are portable, but collections are not")+ Saved Searches(保存搜索,自动更新) | Connector 保存时选 collection;未归档的有专门入口 **Unfiled Items**(右键 My Library 可显示) | 删除 collection **不删条目**(只删分组);tag selector 就地增删筛选 | 文献界共识:分组是"视图"不是"容器",条目永远单份;对 Curator「组内成员可见性」设计有直接启发 |
| **DEVONthink** | Groups(类 Finder 文件夹,可嵌套)+ **replicants**(同一文档在多处出现,"a second entry in the table of contents for the very same document... there is no original"——单数据源多归属)+ tags + smart groups(保存搜索)+ smart rules | **Global Inbox**(全局收件箱数据库,可设为导入默认目的地)→ **See Also & Classify**:内置 AI 引擎按内容/标签给候选组打热力分,双击/⌃C/拖拽归位,⌥ 则变 Replicate;另有 "Classify to…" 一键采纳首选;smart rules 可挂 On Import/On Classifying 等事件全自动执行 | replicant 模型从根上消灭"复制多份";AI 查重("duplicates...detected by DEVONthink's AI");smart rules 事件(On Moving/On Tagging…)可链式动作含 AppleScript | 20 年老库的完整答案:inbox→AI 建议归位→人拍板→规则自动化,四段全有;Curator 各缺口都能在这里找到先例 |
| **Obsidian** | 真实文件夹 + **嵌套标签**(`#inbox/to-read`;`tag:inbox` 前缀匹配全部子标签)+ **双链**("Link anything and everything...Invent your own personal Wikipedia")+ Graph;标签也可写进 YAML 属性(纯文本可移植) | 无内置 inbox;官方文档的嵌套标签示例即流程标签用法(`#inbox/to-read`、`#inbox/processing`) | 社区主流=**MOC**(Map of Content,LYT/Nick Milo:"a note that mainly contains links to other notes, thus 'mapping' the contents")——用普通笔记当目录页,树腐化了由 MOC 接管导航 | 与 Karpathy wiki 层同构的社区实践:index/概念页=手工 MOC;文件夹只是兜底物理归置 |
| **Are.na** | channel(容器,可装 block 也可装其他 channel)+ block(**可 connect 到无限多个 channel**)+ connections("Connections are what join channels and blocks to each other";无 like/favorite,connect 即唯一关系) | 保存即 connect 到某个 channel;无 inbox;channel 内手动拖拽排序 | channel 三种开放度(私有/关闭/开放)+ 协作者;结构靠连接网而非层级 | 纯图模型极端:多归属无限、零层级约束;agent 巡览需要图遍历,树工具(list_dir)不适用 |
| **Fabric**(fabric.so) | spaces(权限+布局)+ folders + tags + kanban 视图 + canvas;AI 后台自动提取元数据/建议标签/识别内容间关系 | **混合组织**:"never punished for not organizing"——手动组织是增强项不是前置条件;不整理的内容靠语义搜索仍可找("a file you saved three months ago and never tagged is still findable") | smart collections 动态分组;官方原则"organize as much or as little as you want" | AI-native 一代的共识形态:手动与自动并存,检索兜底未整理内容;与 Curator「模糊描述可及」(R-C)诉求同源 |
| **Mem**(mem.ai) | Smart Mems:AI 自动打标+自动关联,无文件夹层级 [三方] | 保存即被 AI 自动组织 [三方] | 依赖 AI 自组织;官方文档细节 [未查到] | 同 mymind 路线,来源较弱仅作旁证 |
| **Muse**(theodorehq.com) | 嵌套 collection("Nests collections as deep as you like")+ **多归属**("file one item into many, without duplicating")+ 时间线视图 | 本地 AI 自动打标签/OCR/重命名("Automatic tagging on your Mac...runs entirely on your Mac");原则句:"**The AI drafts the organisation; you always decide.**" | AI 起草、人确认;语义搜索可选 Pro 包;Claude 集成需自带 API key | 最接近 Curator 体量的对照(单人 Mac 工具、$29 买断、本地优先):嵌套+多归属+本地 AI 三合一 |

### 表外补充:agent/LLM 整理的官方能力矩阵(调研问题 4 专题)

| 产品/实践 | agent 整理能力 | 交互形态 | 来源 |
|---|---|---|---|
| Raindrop **Stella** | "Organize my Unsorted bookmarks into collections"、"Suggest a better structure for my library"、"Clean up my tags — merge duplicates like 'recipe' and 'recipes'";**"Stella suggests changes — you review and approve before anything is applied"** | 对话式,建议-确认制;Pro 功能,beta | [官方原文] help.raindrop.io/stella.md |
| Raindrop **MCP** | 14 个工具:`find_misplaced_bookmarks`(检测放错 collection)、`find_mistagged_bookmarks`(检测不合适标签)、`merge_collections`、`update_tags`(rename or merge)、`update_bookmarks` 等;读工具标 readOnlyHint | Streamable HTTP + OAuth 2.1,接入 Claude/ChatGPT/Cursor 等 | [官方原文] help.raindrop.io/integrations/mcp.md |
| **Eagle Skill / MCP**(Eagle 5 EA) | 标签清理("My tags are a mess. Fix them."→同义词/拼写错误/低使用率→合并/删除/分组方案→确认执行)、文件夹结构规划重组、多语言标签翻译、批量改写、agent 自主采集网页图片入库;"they don't just chat — they take action";官方分工:**AI Action=执行者(快),MCP=规划者(慢)** | Skill 开箱即用 / MCP 接任意 agent | [官方原文] eagle.cool/blog/post/eagle-plugin-mcp-skill、eagle5-teaser |
| **Anybox MCP** | `search_links`/`get_link`/`get_article`/`save_link`/`update_link`/`move_to_trash`;嵌套标签与文件夹用路径名 `Work/Reading` 寻址;`move_to_trash` 标 destructiveHint;"Nothing is ever deleted permanently through the server, and nothing leaves your Mac" | 本机 localhost + API key,默认关闭 | [官方原文] anybox.app/mcp |
| **GoodLinks MCP** | "lets AI assistants read and update your GoodLinks library":按标签/未读/星标筛选、保存链接并打标、读正文与高亮 | 本地 stdio,打包在 app 内,需开 Settings > API | [官方原文] goodlinks.app/help/mcp-server/ |
| **DEVONthink** Classify/See Also | "the main interface to DEVONthink's brain, our built-in AI engine";建议组带热力分;`Based on content` / `Based on tags` 两种匹配;Classify to… 一键采纳;smart rules 挂 On Import/On Classifying/On Tagging 等事件自动执行 | inspector 面板内建议,人选或一键 | [官方原文] DEVONthink 3.8.2 Help: inspectors-seealso、appendix-smartrules |
| **mymind / Mem / Fabric** | 全自动或半自动后台组织(见 §1 表) | 无对话式 agent 入口(mymind/Mem);Fabric 有 AI chat | [官方原文 mymind/Fabric;三方 Mem] |
| 社区实践(Karpathy LLM Wiki 生态之外) | Claude Code 整理 Obsidian vault(r/ObsidianMD 帖);Claude Code 把 137 条书签归入嵌套文件夹带标签("10 bookmarks every 30 seconds");TermDock 教程用 MCP 给 agent 直连 vault(search/read/create/link) | agent CLI + 文件系统/MCP | [三方] Reddit、LinkedIn、termdock.com(2026) |

---

## §2 可借鉴的组织模式(5 个)

### 模式 1:双轴分工——「单归属容器 + 多归属标签」

- **谁在用**:Raindrop("A bookmark lives in one collection, but tags let you label it with multiple keywords",[官方原文] tags.md/collections.md)、Eagle(文件夹单归属+标签横切)、GoodLinks(纯标签)、Anybox(嵌套标签承担层级+Smart List 承担视图)。反例:Zotero/DEVONthink/Muse/Are.na 的容器本身就是多归属。
- **解决什么**:一物多位(一个 GitHub 仓库既是"Rust"又是"数据库"又是"想试")——树只能放一处,标签补横切;Raindrop FAQ 明说单归属的代价:想进两个 collection 只能存两份副本([官方原文] collections.md FAQ)。
- **对 Curator 的适配点**:现状已是「分组(树)+ 标签」双轴雏形,与业界主流一致。
- **冲突点**:双轴需要明确分工约定,否则标签长乱(用户 §6.2 问题 2 原话担忧);Zotero 官方点出「tags are portable, collections are not」——标签跟条目走、分组跟库走,导出/迁移时两轴命运不同。

### 模式 2:Inbox 流水线——「先收后分,AI 建议、人拍板」

- **谁在用**:Raindrop(Unsorted 内置收件箱 + 扩展保存时 AI 建议归属 + Stella 批量整理 Unsorted)、DEVONthink(Global Inbox 默认落脚 + Classify 热力分建议 + "Classify to…" 一键采纳)、Muse("The AI drafts the organisation; you always decide.")、Eagle 5(导入时 auto-sort,用户定规则)。
- **解决什么**:「收藏的冲动」和「分类的脑力」不同步——收的时候不想分,分的时候不想收;inbox 把两个动作解耦。
- **对 Curator 的适配点**:已有「未打标」智能入口,可视为半成品 inbox;浏览器扩展收录时不强制选组=天然 Unsorted 语义。
- **冲突点**:inbox 不清就变成垃圾场;DEVONthink 用「AI 建议+一键采纳」降低清箱成本,Raindrop 干脆让 Stella 代清——清箱动力依赖建议质量。

### 模式 3:agent 治理工具面——「misplaced/mistagged 巡检 + merge/rename 级联」

- **谁在用**:Raindrop MCP(`find_misplaced_bookmarks`/`find_mistagged_bookmarks`/`merge_collections`/`update_tags` rename-or-merge,全部 agent 可调,[官方原文]);Eagle Skill("My tags are a mess. Fix them." → 合并/删除/分组方案 → 确认执行);Raindrop 手动侧也有 Merge collections、Delete all empty collections。
- **解决什么**:库腐化是常态,靠人守规矩不可持续;把治理做成**可被 agent 调用的原子操作**(检测放错、检测烂标签、合并、级联重命名),治理从「人的自律」变「agent 的巡检」。
- **对 Curator 的适配点**:直接对上 §6.1 缺口清单——`list_dir`(agent 看组内成员)、`tags` 总览(agent 知道既有标签体系);Raindrop 的四个 MCP 治理工具就是现成的接口设计参照。
- **冲突点**:写操作需确认制(Raindrop Stella "you review and approve";Anybox 给 `move_to_trash` 标 destructiveHint)——agent 整理与人审的边界要显式设计,否则 agent 一次误判毁树。

### 模式 4:保存搜索即视图——「临时集合不占树位」

- **谁在用**:Zotero(Saved Searches,自动更新)、DEVONthink(smart groups,"similar to 'Saved Search' folders in the Finder")、Anybox(Smart Lists)、mymind(Smart Spaces)、Raindrop(Filters,"A filter only appears when at least one bookmark matches")。
- **解决什么**:很多"分组需求"其实是一次性视角(本周收的、未读的、某标签交集);做成保存搜索就不用建正式分组,树不膨胀。
- **对 Curator 的适配点**:对应 §6.4「过滤语法保存为智能视图」的悬置项;五家先例说明这是标配而非炫技。
- **冲突点**:智能视图与真分组在侧栏并存时,用户要分清「实体 vs 视图」(Raindrop 用分栏区隔,Eagle 用 Smart Folder 独立区)。

### 模式 5:策展层/索引页——「容器之上再长一层导航」

- **谁在用**:Obsidian 社区 MOC(LYT 官方定义:"a note that mainly contains links to other notes, thus 'mapping' the contents",[三方] blog.linkingyourthinking.com);Are.na(channel 可 connect 进其他 channel,官方 connections.md);Karpathy LLM Wiki 的 wiki/ 层与 index.md(gap 文档 §6.1.1 已查证)。
- **解决什么**:树深了/标签乱了之后,导航不该继续依赖树本身;用"关于分组的分组"(目录页/概念页)做二级索引,树退化成物理归置。
- **对 Curator 的适配点**:与 wiki 层核心缺口(概念页/实体页/总览页 + index)完全同构;MOC 证明这层可以由普通条目充当,不需要新数据结构。
- **冲突点**:MOC 要人维护(Obsidian 社区痛点);Karpathy 范式的答案恰是让 LLM 全权维护这层——两种立场(手写 MOC vs agent 自维护 index)在 Curator 里要选边或混合。

---

## §3 Curator 组织模型选项清单

> 每项评估三维度:用户成本 / agent 友好度 / 与 LLM Wiki 三层(raw-wiki-schema + index-first)契合。事实依据全部来自 §1/§2;选项本身为归纳,非单一产品先例(标注业界最近似者)。

### 选项 A:纯多层目录(树,单归属)+ 搜索兜底

最近似:Eagle 文件夹侧、Raindrop collection 侧(去掉标签轴的假想形态)。

- **用户成本**:建夹/拖拽/命名,心智最简单(一物一位);但一物多位时要硬选(Raindrop FAQ 承认只能存副本);未归档需 inbox 兜底。
- **agent 友好度**:高——树+`list_dir`+每组 `_index.md` 即 index-first 导航,move 语义单一;Raindrop MCP 证明 merge/detect 均可在纯树上实现。
- **LLM Wiki 契合**:raw=条目、组目录即 wiki 层容器、schema=组结构约定;三层映射最直白。横切关系(同属多主题)只能靠 wiki 层互链补,raw 层表达不了。

### 选项 B:目录(单归属/可嵌套)+ 标签(多归属/可嵌套)双轴 + 智能视图

最近似:Raindrop / Eagle / Anybox 主流形态;Curator 现状即此雏形。

- **用户成本**:最高——两套系统要守分工(用户原话担忧"自由标签会不会长乱");业界对策是治理工具(合并/级联/巡检)而非砍轴。
- **agent 友好度**:中高——agent 可用标签做模糊召回、用目录做导航,但需同时治理两轴;前置缺口:`tags` 总览、merge/rename 级联(对标 Raindrop `update_tags`/`find_mistagged_bookmarks`)。
- **LLM Wiki 契合**:好——标签天然是 wiki 层实体页/概念页的素材来源(agent 可从高频标签生成概念页);风险是标签腐化直接污染 wiki 层质量。

### 选项 C:agent 全自动归位,人只管收藏(无手动分组或分组全由 AI 维护)

最近似:mymind、Mem、Fabric 的自动轴("never punished for not organizing")。

- **用户成本**:最低——收了不管;代价是失去可巡览结构(mymind "Folders are dead" 同时意味着没有树可逛),且归属正确性不可见。
- **agent 友好度**:归位全靠 AI,看似最高;但**查询**时 agent 也只剩搜索一条路(无树可 index-first),与 Karpathy "index-first, search 兜底"的次序相反。
- **LLM Wiki 契合**:部分——raw 层完美契合(条目不可变、人只收);但 wiki 层若也全自动生成,人无法审校策展质量;schema 层退化为 AI 内部规则,不透明。
- **业界注意**:全自动派(mymind)与 Curator「多层分组的收集」愿景正面冲突——用户要的是看得见的分层,不是隐形分层。

### 选项 D:人管树 + inbox 流水线 + agent 建议/巡检(混合)

最近似:Raindrop(Unsorted+AI 建议+Stella)、DEVONthink(Inbox+Classify)、Muse("AI drafts, you decide")、Eagle 5(人定规则 AI 执行)。

- **用户成本**:收进 inbox 零成本;定期清箱时按建议一键归位;建组仍由人发起(保留策展感)。
- **agent 友好度**:高——建议-确认制兼顾自动化与安全(Raindrop "you review and approve");治理靠 misplaced/mistagged 巡检工具面;agent 既是归位执行者又是 wiki/index 维护者。
- **LLM Wiki 契合**:最高——raw=条目(人收)、wiki=组+_index(agent 写、人审)、schema=AGENTS.md 约定整理工作流;三层职责与「建议-确认」边界一一对应。
- **实现复杂度注意**(事实):这是四家里工程量最重的路线——Raindrop 为此建了 14 个 MCP 工具 + Stella 双入口,Eagle 分成 Skill/MCP 两套接法;Curator 已有 MCP 基础,增量在治理工具与确认 UI。

---

## §4 来源列表

### 已拉取核实的官方原文(curl/WebFetch 于 2026-11-04)

1. Raindrop Collections(单归属/Unsorted/嵌套/Merge/删空夹/多归属 FAQ):https://help.raindrop.io/collections.md
2. Raindrop Filters(动态筛选/操作符表/坏链重复):https://help.raindrop.io/filters.md
3. Raindrop Tags(collection 单归属+标签多归属):https://help.raindrop.io/tags.md
4. Raindrop Stella AI(整理示例/建议-确认制):https://help.raindrop.io/stella.md
5. Raindrop MCP(14 工具含 find_misplaced/find_mistagged/merge_collections):https://help.raindrop.io/integrations/mcp.md
6. Anybox Getting Started(嵌套标签/Smart List 定义/无 inbox):https://anybox.app/getting-started
7. Anybox MCP Server(6 工具/路径寻址/destructiveHint/本机私有):https://anybox.app/mcp
8. GoodLinks MCP Server(本地 stdio/read+update):https://goodlinks.app/help/mcp-server/
9. GoodLinks 官网(标签+星标定位、Notebook、Actions):https://goodlinks.app/
10. Zotero Collections and Tags(多归属/嵌套/Unfiled Items/删组不删条目/tags portable):https://www.zotero.org/support/collections_and_tags (从 /support/collections 302 重定向)
11. Zotero Quick Start Guide(Saved Searches/tag selector,沿用于上份调研):https://www.zotero.org/support/quick_start_guide
12. DEVONthink 3.8.2 Help — See Also & Classify(AI 引擎/热力分/Classify to…/Replicate):https://download.devontechnologies.com/download/devonthink/3.8.2/DEVONthink.help/Contents/Resources/pgs/inspectors-seealso.html
13. DEVONthink 3.8.2 Help — Smart Rules 事件与动作(On Import/On Classifying 等):https://download.devontechnologies.com/download/devonthink/3.8.2/DEVONthink.help/Contents/Resources/pgs/appendix-smartrules.html
14. DEVONthink 3.8.2 Help — Glossary(Group/Global Inbox/Replicant/Smart group/Duplicate 定义):https://download.devontechnologies.com/download/devonthink/3.8.2/DEVONthink.help/Contents/Resources/pgs/appendix-glossary.html
15. Obsidian Help — Tags(嵌套标签语法/前缀匹配/YAML tags):https://publish.obsidian.md/help/tags
16. Obsidian 官网(双链/Graph/tags 卖点):https://obsidian.md/
17. Are.na Help — Channels(channel 定义/可嵌 channel/三种开放度):https://help.are.na/docs/getting-started/channels.md
18. Are.na Help — Blocks("connected to an infinite number of channels"):https://help.are.na/docs/getting-started/blocks.md
19. Are.na Help — Connections("Connections are what join channels and blocks"):https://help.are.na/docs/getting-started/connections.md
20. mymind 官网("Folders are dead"/Smart Spaces auto-sort/双链/Top of Mind/Serendipity):https://mymind.com/
21. Eagle 官方博客 — 组织三法(拖拽/Alt 复制/Auto Tagging/批量建夹建标签):https://eagle.cool/blog/post/how-to-quickly-organize-files-in-eagle-app
22. Eagle 5 teaser(AI Action 自动命名/打标/分类,"You set the rules, and AI follows them";本地 AI Search):https://eagle.cool/blog/post/eagle5-teaser
23. Eagle Skill/MCP("My tags are a mess. Fix them."/文件夹规划/AI Action=执行者 MCP=规划者):https://eagle.cool/blog/post/eagle-plugin-mcp-skill
24. Eagle Support — Smart Folders("a kind of folder with special features",正文较薄仅作辅证):https://eagle.cool/support/article/smart-folders
25. Fabric 组织功能页("never punished for not organizing"/AI 建议标签/智能集合):https://fabric.so/features/organization
26. Muse by Theodore(嵌套+多归属不重复/本地自动打标/"The AI drafts the organisation; you always decide.")https://www.theodorehq.com/muse

### 三方来源(用作旁证,梯级低于官方)

27. GoodLinks 1.8.5 nested tags 更新(官方 X 帖)+ 2.0 评测:https://x.com/goodlinksapp/status/1737431355385131223 、https://www.macstories.net/reviews/goodlinks-2-0-the-automation-focused-read-later-app-ive-always-wanted
28. mymind Smart Spaces = 保存搜索式自动分区(App Store 描述 + 评测):https://apps.apple.com/ro/app/mymind-extend-your-mind/id1520332347
29. LYT Glossary — MOC 定义(Nick Milo):https://blog.linkingyourthinking.com/notes/lyt-glossary
30. Claude Code 整理 Obsidian vault:https://www.reddit.com/r/ObsidianMD/comments/1l50vlh/claude_code_organized_my_notes
31. Claude Code 整理 137 条书签:https://www.linkedin.com/pulse/how-i-used-claude-code-organize-137-bookmarks-under-hour-bullock-knyne
32. TermDock — MCP 直连 vault 整理散乱笔记:https://www.termdock.com/en/blog/organize-scattered-notes-ai-cli
33. Mem Smart Mems 自动组织(对比文):https://ainotely.com/blog/ainotely-vs-mem-ai
34. DEVONthink 论坛 — Classify 实战与局限性讨论:https://discourse.devontechnologies.com/t/devonthinks-built-in-classification-becoming-more-unreliable-for-me/86155

### 未查到 / 未确认

- 名为「Anything」的 AI 收集工具:多轮检索未找到该名称的明确产品(疑与 Anybox 混淆),如实标注 [未查到]。
- Mem 官方文档级来源(Smart Mems 机制):仅三方对比文,[未查到官方原文]。
- Obsidian Help 的 Internal links / Files and folders 单页正文(help 域名 301 后正文抓取为空):以官网首页双链卖点 + LYT MOC 定义替代,单页细节 [未确认]。
- Zotero saved_searches 独立文档页(404,Saved Searches 引文出自 Quick Start Guide)。
- Are.na、mymind、GoodLinks 的 agent/LLM 对话式整理入口:官方文档未见(Are.na/mymind 无,GoodLinks 仅 MCP 读写),[未查到] 不代表不存在。
