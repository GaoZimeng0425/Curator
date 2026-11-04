## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-28T12:35:32Z
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/traceability.json > upstream_ids（US3.3 的 AC3.3.1/AC3.3.2 未声明） | 故事映射把 US3.3 列为「U1; U4（U4 侧栏标签组）」，但 upstream_ids/coverage 完全没有 AC3.3.1、AC3.3.2；设计内容同样缺失——functional-spec W1 与 frontend-components 的 SidebarPartitionBar 侧栏只有五类分区+全部/最近，没有 AC3.3.2 要求的「高频标签（top 12）列出可点选」标签组，DESIGN.md v5 布局节也保留「标签(高频 12)」侧栏分区。AC3.3.1（跨类标签筛选）尚被 W2 FilterBar 标签维度顺带覆盖，AC3.3.2 无法从本规格实现 | 在 W1 与 SidebarPartitionBar 补「高频标签 top 12」分组及其点选即按标签过滤的交互，并在 traceability.json 增加 AC3.3.1/AC3.3.2 两行 coverage | New |
| R-02 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W4 第 4 步（补抓经 C2 refetch） | 设计把「稍后补抓」入口路由到 C2 的 refetch 动词（W4 第 4 步、frontend-components「API 集成点」、traceability AC1.2.3 的 target 三处同写），但契约汇总的 C2 只定义 CaptureSubmitting.submit 一个动作；MetadataFetching 是 u2 内部依赖，未对 u4 开放。AC1.2.3 的 U4 侧补抓触发当前没有任何契约通道可用 | 与 u2 协调在 C2 契约新增补抓动词（u2 为契约 owner），或改写 W4 与 API 集成点为契约实际支持的路径/将 AC1.2.3 改判归属，并同步修正 traceability 中 AC1.2.3 的 target | New |
| R-03 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/frontend-components.md > API 集成点 | U4 需要渲染设计图网格占位的图缩略（W1 第 2 步，Q2=A）与 AC2.5.2 的图片缺失占位+「在访达中显示库目录」，但 API 集成点只声明 C1/C2：C1 仅提供不透明 imageFileRef，唯一能解析图片/缩略图的 C3（ImageStoring resolve/thumbnail）消费者列表为 u2/u5、不含 u4，且 C3 明言库目录布局是 u3 内部实现不得被消费方假设——而组件目录又写 Presentation 依赖 ImageStore（图片加载）。开发者无从得知缩略图与访达库目录入口从哪条缝取数 | 在设计中显式声明 U4 取得图片解析/缩略图与库目录定位的集成点（扩展 C3 消费者名单或另立明确通道），并写入 frontend-components 的 API 集成点一节 | New |
| R-04 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/functional-spec.md > W3 第 1 步（C1 update） | W3 与 API 集成点写「经 C1 update（TECH COMBO/笔记）」，但 C1 契约只定义 find/upsert/snapshot/mark：笔记写入属 UserMarking.mark，组合清单编辑应走 ItemStoring.upsert，契约中不存在 update 动词，实现期会在 C1 上找不到该调用 | 将 W3 与 API 集成点的措辞改为契约实际动词（mark/upsert），消除命名歧义 | New |
| R-05 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/traceability.json > upstream_ids（US4.3 的 AC4.3.1-4 未声明） | 故事映射把 US4.3 指派给 U4、ADR-005 明言退役清单经 AC4.3.4 落实，规格正文也已实际覆盖（侧栏无收件箱、新收录直进分区、⌘1-4 改详情聚焦、退役清单），但 traceability 未声明 AC4.3.1-AC4.3.4 任何一行 coverage | 为 AC4.3.1-4 补 coverage 行，分别指向 W1（侧栏无收件箱）、W4（直进分区）、W3（详情聚焦设状态）与收件箱退役清单 | New |
| R-06 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u4-gallery-ui/functional-design/frontend-components.md > Toolbar | 故事映射 US1.5 备注明言「唤起 U4 面板（入口按钮在 U4 顺带）」，FR2.3 与 AC1.5.2 要求工具栏「+」按钮弹出与 US1.1 相同的收录面板，但两份工件的工具栏只有 SearchField/FilterBar/SortMenu，W4 也只写了 ⌘⇧C 一个入口，工具栏「+」按钮漏设计，AC1.5.2 将无法通过 | 在 Toolbar 组件树与 W4 中补「+」按钮入口，行为同 ⌘⇧C 唤起 CapturePanel | New |

### Validation Tool Results

| Tool | Result | Interpretation |
|---|---|---|
| （none） | 本阶段无配置的验证工具，brief 明示无测试命令适用 | 结论基于对 27 项已声明 AC 与故事映射、C1/C2/C3 契约、ADR-005、DESIGN.md v5 的逐项交叉核对 |

### Summary

规格主体质量高：W1-W5 与 27 项已声明 AC 对位准确、AC2.1.2 延期以 Q2=A 网格占位+U5 挂点诚实框定、退役清单与 ADR-005/Q1=A 的语义拆分清晰、组件清单与 DESIGN.md v5 一致。未达 READY 的核心是三处跨缝缺口：故事映射指派给 U4 的 US3.3 侧栏标签组整体缺失，以及补抓（C2 refetch）与图片解析/缩略图两条数据缝在既有契约中不存在或未对 u4 开放，实现者将被迫猜测。
