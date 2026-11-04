## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-28T12:55:37Z
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/traceability.json > upstream_ids（US3.3 的 AC3.3.1/AC3.3.2 未声明） | 故事映射把 US3.3 列为「U1; U4（U4 侧栏标签组）」，但 upstream_ids/coverage 完全没有 AC3.3.1、AC3.3.2；设计内容同样缺失——functional-spec W1 与 frontend-components 的 SidebarPartitionBar 侧栏只有五类分区+全部/最近，没有 AC3.3.2 要求的「高频标签（top 12）列出可点选」标签组，DESIGN.md v5 布局节也保留「标签(高频 12)」侧栏分区。AC3.3.1（跨类标签筛选）尚被 W2 FilterBar 标签维度顺带覆盖，AC3.3.2 无法从本规格实现 | 在 W1 与 SidebarPartitionBar 补「高频标签 top 12」分组及其点选即按标签过滤的交互，并在 traceability.json 增加 AC3.3.1/AC3.3.2 两行 coverage | Resolved (reviewer) |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W4 第 4 步（补抓经 C2 refetch） | 设计把「稍后补抓」入口路由到 C2 的 refetch 动词（W4 第 4 步、frontend-components「API 集成点」、traceability AC1.2.3 的 target 三处同写），但契约汇总的 C2 只定义 CaptureSubmitting.submit 一个动作；MetadataFetching 是 u2 内部依赖，未对 u4 开放。AC1.2.3 的 U4 侧补抓触发当前没有任何契约通道可用 | 与 u2 协调在 C2 契约新增补抓动词（u2 为契约 owner），或改写 W4 与 API 集成点为契约实际支持的路径/将 AC1.2.3 改判归属，并同步修正 traceability 中 AC1.2.3 的 target | Resolved (reviewer) |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/frontend-components.md > API 集成点 | U4 需要渲染设计图网格占位的图缩略（W1 第 2 步，Q2=A）与 AC2.5.2 的图片缺失占位+「在访达中显示库目录」，但 API 集成点只声明 C1/C2：C1 仅提供不透明 imageFileRef，唯一能解析图片/缩略图的 C3（ImageStoring resolve/thumbnail）消费者列表为 u2/u5、不含 u4，且 C3 明言库目录布局是 u3 内部实现不得被消费方假设——而组件目录又写 Presentation 依赖 ImageStore（图片加载）。开发者无从得知缩略图与访达库目录入口从哪条缝取数 | 在设计中显式声明 U4 取得图片解析/缩略图与库目录定位的集成点（扩展 C3 消费者名单或另立明确通道），并写入 frontend-components 的 API 集成点一节 | Resolved (reviewer) |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W3 第 1 步（C1 update） | W3 与 API 集成点写「经 C1 update（TECH COMBO/笔记）」，但 C1 契约只定义 find/upsert/snapshot/mark：笔记写入属 UserMarking.mark，组合清单编辑应走 ItemStoring.upsert，契约中不存在 update 动词，实现期会在 C1 上找不到该调用 | 将 W3 与 API 集成点的措辞改为契约实际动词（mark/upsert），消除命名歧义 | Unresolved |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/traceability.json > upstream_ids（US4.3 的 AC4.3.1-4 未声明） | 故事映射把 US4.3 指派给 U4、ADR-005 明言退役清单经 AC4.3.4 落实，规格正文也已实际覆盖（侧栏无收件箱、新收录直进分区、⌘1-4 改详情聚焦、退役清单），但 traceability 未声明 AC4.3.1-AC4.3.4 任何一行 coverage | 为 AC4.3.1-4 补 coverage 行，分别指向 W1（侧栏无收件箱）、W4（直进分区）、W3（详情聚焦设状态）与收件箱退役清单 | Resolved (reviewer) |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/frontend-components.md > Toolbar | 故事映射 US1.5 备注明言「唤起 U4 面板（入口按钮在 U4 顺带）」，FR2.3 与 AC1.5.2 要求工具栏「+」按钮弹出与 US1.1 相同的收录面板，但两份工件的工具栏只有 SearchField/FilterBar/SortMenu，W4 也只写了 ⌘⇧C 一个入口，工具栏「+」按钮漏设计，AC1.5.2 将无法通过 | 在 Toolbar 组件树与 W4 中补「+」按钮入口，行为同 ⌘⇧C 唤起 CapturePanel | Resolved (reviewer) |
| R-07 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W4 第 2 步（类型预填，AC1.1.2） | 面板预填写「经 C2 suggestedType/inference 结果预填」，但契约 C2 只定义 submit 一个动词：suggestedType 是调用方已知类型时直传的输入字段，C2 没有任何提交前的识别通道；u2 功能规格把 CaptureTypeInference.infer 放在 submit 内部（其 W1 第 1 步），未向面板暴露。「契约接缝与增补请求」节也未为该缝隙立项——TypePicker 的预填取数无契约通道，实现者只能自行猜测（在 u4 复制识别规则又违背「类型识别规则 U2 定义」的单元边界） | 在「契约接缝与增补请求」节补一条 C2 增补请求（owner=u2，additive 暴露提交前类型识别只读面，如 infer/preview），或改写 W4 第 2 步与 frontend-components TypePicker/CapturePanelModel 的取数路径，明确面板如何获得识别结果，两文件保持一致 | New |
| R-08 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W1 第 1 步（高频标签组）与同目录 frontend-components.md > API 集成点 | 两处写「经 C1 纯函数查询 tagCounts/topTags」，但契约 C1 的 LibraryQuerying 只有 (items, marks, query) -> [LibraryItem] 的形状，u1 功能规格 W3 也未定义任何标签频次查询（仅 u1 rules.md BR1.5 承诺「高频 top12 进侧栏数据」）——该查询面在契约与提供方设计中均不存在，且未列入增补请求 | 在「契约接缝与增补请求」节补 C1 增补请求（owner=u1，tagCounts/topTags 纯函数），或改写为「从 C1 snapshot 派生计数」，两处保持一致 | New |
| R-09 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/traceability.json > upstream_ids / coverage | 共享故事 US1.4（U2;U3;U4）的 AC1.4.2（原图片文件被移动/删除后缩略图与大图仍正常显示）未声明未覆盖；已列 34 项均为 stories.md 真实 AC 且目标可解析，仅缺这一项共享故事准则 | 在 upstream_ids 与 coverage 补 AC1.4.2 一行（如 N/A，target 说明图片落盘归 u3 经 C3 store、显示经 C3 resolve 只读面） | New |
| R-10 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W1 第 2 步（设计图网格占位）与 W3（详情浮层四类变体） | Q2=A 占位期内设计图卡片的点击行为未指定：W3 详情浮层只有产品/文章/视频/技术栈四类变体（无设计图），大图浮层又标注「随 U5 瀑布流启用」——占位网格中设计图卡片点开是什么没有答案 | 补一句占位期交互（例如占位期点击开 LargeImageOverlay 简版或暂不响应，U5 落地后替换为完整行为） | New |
| R-11 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > 收件箱退役清单 | 「AC4.3 覆盖说明」整段插在退役清单表格第 3 行与末行之间，把表格截断：末行「收件箱 badge/琥珀金该用途」脱离表头成孤立行，渲染即碎 | 把该说明段落移到表格之后（或改为表后小节），使退役清单四行数据成一张完整表 | New |

> R-01 Reviewer note: W1 第 1 步现含「高频标签组（top 12 可点选，AC3.3.2）」、第 4 步跨类标签筛选（BR1.5 统一命名空间，AC3.3.1）；AC3.3.1/3.3.2 已入 traceability（目标 W1 第 4/1 步，均可解析），SidebarPartitionBar 组件亦承载标签组。标签频次取数缝隙另立 New findings 一行

> R-02 Reviewer note: 新增「契约接缝与增补请求」节：C2 增补请求 owner=u2、按 C2 versioning 以 additive 方式补记 refetch，落地前 U4 以「对 C2 refetch 的调用面」设计；经对 u2 功能规格的单文件核查，其 W2 确已定义 refetch(canonicalKey)，请求有落地依据

> R-03 Reviewer note: C3 增补请求 owner=u3 明确：consumers 增补 u4（只读 resolve/thumbnail/libraryLocation，写路径仍归 u2/u5），并明令「禁止 U4 假设 u3 的目录布局」；frontend-components API 集成点同步声明 C3 只读面

> R-04 Reviewer note: 勘误已声明「无自有 update 动词（C1 为 snapshot/find/mark/upsert）」，但正文残留两处旧动词：functional-spec W3 第 1 步「增删即时保存经 C1 update」、frontend-components「状态设计」DetailModel「经 C1 mark/update」；应统一改为 C1 upsert（BR1.4 语义）

> R-05 Reviewer note: AC4.3.1-4 四行已入 traceability，目标均可解析（退役清单第 1 行 / W4 第 2 步 / W3 第 3 步 / 退役清单第 2 行），正文亦有「AC4.3 覆盖说明」段整体承载

> R-06 Reviewer note: Toolbar 下新增 AddEntryButton（「+」唤起与 ⌘⇧C 相同的收录面板，AC1.5.2），traceability AC1.5.2 → AddEntryButton，spec AC4.3 覆盖说明同步提及

### Summary

六项先前发现中五项（R-01/02/03/05/06）经对照当前工件与契约核实为真修复；仍开放的是 R-04 的两处「C1 update」残留，以及本轮新发现的最大问题——AC1.1.2 的提交前类型预填在 C2 无通道且未像 refetch 那样列入增补请求。零 Critical、1 Major（≤2），按裁决规则 READY。
