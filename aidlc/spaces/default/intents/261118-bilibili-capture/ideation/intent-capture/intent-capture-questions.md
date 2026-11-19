# 意图澄清问卷 — bilibili-capture

## Sources

- [desc] Initial description: "扩展一下收集,收藏 B 站视频"
- [scope] Workflow-selected scope: `feature`.
- [memory:M1] `aidlc/spaces/default/memory/team.md#Way of Working`: "我们（单人 + AI 协作）**单主干开发**：一切工作以 `main` 为基线与合入目标；每个功能块（AI-DLC Bolt）在 `bolt-<id8>_<slug>` 分支上开发，完成后 **squash 合并为 `main` 上的一个提交**（访谈 Q1=A 确认；与 `aidlc/spaces/default/memory/org.md` `## Way of Working` 框架默认一致）。"

---

## Q1. [产品] 要解决的核心问题

现状:B 站链接能收成 videoLink 条目,但标题靠 og 标签兜底、无封面/时长/UP 主,b23 短链与 BV 长链同视频判成两条;详情页无视频展示与播放能力。这次要补哪块?

- A. 收不全:补齐元数据与判重归一
- B. 回看不便:库里直接回看
- C. 两者一起补
- X. Other (please specify)

[Answer]: C 两者一起补(2026-11-18 亲答;范围确认轮)

## Q2. [产品] 目标用户与受益方式

- A. 用户本人:单人使用的个人知识库,B 站视频作为学习/研究资料纳入统一收集与检索 [memory:M1]
- B. 泛内容收藏者群体(未来可能分享)
- C. Not identified
- X. Other (please specify)

[Answer]: A 你本人(2026-11-18 亲答)

## Q3. [产品] 成功指标

- A. 主观验收清单
- B. 定量指标(如条目元数据完整率、收录耗时)
- C. None——第一版不做量化指标
- X. Other (please specify)

[Answer]: A 主观验收清单(2026-11-18 亲答)

## Q4. [产品] 发起时机

- A. 机会驱动:UI 重构刚合入 main,「扩展收集」是既定产品方向的下一步 [desc]
- B. 技术债驱动
- C. 外部压力/需求方推动
- D. Not applicable
- X. Other (please specify)

[Answer]: A 机会驱动(2026-11-18 亲答)

## Q5. [产品] 干系人与决策权

- A. 单人项目:范围与优先级决策全在用户,重大决策经本流程审批关卡;AI 协作者仅执行与建议 [memory:M1]
- B. 有其他干系人(请在 Other 里说明)
- C. Not identified
- X. Other (please specify)

[Answer]: A 决策全在你(2026-11-18 亲答)

## Q6. [产品] 沟通与汇报节奏

- A. 无正式汇报:阶段审批关卡即同步点(用户已选定「只在审批关卡停」)
- B. 需要定期文字总结
- C. Not applicable
- X. Other (please specify)

[Answer]: A 关卡即同步(2026-11-18 亲答)

## Q7. [产品] 第一版边界(select all that apply)

工作流已选定 feature 流程(30 阶段)[scope]。这是问产品本身第一版**不做什么**:

- A. 番剧/影视(ss/ep 链接)与直播(live.bilibili.com)不接入,回落通用收录
- B. 不做视频离线缓存/下载
- C. 不做弹幕、评论、点赞等社区互动数据
- D. YouTube 等其它视频站第一版不接入(字段设计保持通用,后续可扩)
- E. 多 P 分集不单独成条(统一归到 BV 根条目)
- F. 以上都不排除(第一版全都要)
- X. Other (please specify)

[Answer]: A, B, C(2026-11-18 亲答,多选;D/E 两项转 Q8 追问)

## Q8. [产品] 边界追问:其它视频站与多 P 分集

- A. 其它站不接(字段保持通用)+ 多 P 归并到 BV 根
- B. 其它站不接 + 多 P 每分 P 单独成条
- C. 其它站第一版也要接(在 Other 里说明哪个站)
- X. Other (please specify)

[Answer]: A 其它站不接+多P归并(2026-11-18 亲答)

## Q9. [产品] 回看形态(存档确认)

用户在发起本意图前的 2026-11-18 会话中,对「回看怎么打开」已做结构化选择:

- A. 详情页内嵌播放器(库内直接播,不跳网页)
- B. 打开原链(跳 B 站网页)
- X. Other (please specify)

[Answer]: A 详情页内嵌播放器(2026-11-18 会话拍板,此处存档;实现细节留设计阶段)

## Assumption Confirmation

以下假设保留在产物中,请确认处理方式:

- [assumption] B 站公开视频接口可用性构成外部依赖;2026-11-18 实测无鉴权可用。若平台日后加鉴权或风控,按既有「降级为通用收录」路径回退,不阻断收录。

- A. Accept assumptions
- B. Convert to follow-up questions

[Answer]: A. Accept assumptions
