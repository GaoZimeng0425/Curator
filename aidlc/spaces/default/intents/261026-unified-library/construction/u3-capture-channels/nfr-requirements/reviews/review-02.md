## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30
**Iteration:** 2
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | nfr-requirements/security-requirements.md NFR5.2 行（L15）+ tech-stack-decisions.md T7/验证方式（L15、L20） | NFR5.2（通道降级不阻断主应用）是安全需求表中唯一没有任何验证锚点的 ID 行：行内未像 NFR4.5 那样内嵌测试断言，T7 与「验证方式」两处也只覆盖 401/400/413/500/5s、原子写、缩略图回落——degraded 启动路径（端口耗尽/启动异常 → 目录不写、通道关闭）、「进程内收录照常」、ShareExtension 失败即时呈现（BR3.8）三者均无 XCTest 锚点；且 NFR7.5 提到的「注入的 endpoint 构造器」在 entities.md 的 ShareSubmission（现读 channel.json、无注入缝）中不存在，扩展侧整块（载荷转换/单次 POST/appNotRunning/channelUnreachable 映射）按现有设计不可测 | 在 T7/验证方式补齐：注入启动失败（如端口被占）断言返回 degraded 且 channel.json 不写、进程内 C2 直调不受影响的组合根级断言；并为 ShareSubmission 定义可注入接缝（channel 目录读取/endpoint 构造器）使「单次 POST、失败态映射、目的地仅回环」可测——接缝增补回写 entities.md 或在 T7 显式声明 | New |
| R-02 | Major | nfr-requirements/traceability.json NFR2/NFR3 行（L7-L8）+ security-requirements.md「认证与授权」节（L7） | traceability 的 OK 行未按阶段契约锚定到本阶段制品行：NFR2/NFR3 标 OK 但 target 全是指向 functional-design 的 BR3.6/3.8/3.2/FR7.1 散文，本单元不存在任何 NFR2.x/NFR3.x 子号行（安全需求表仅有 4.5/4.6/5.2/7.5/7.6），T# 也未引用；同时 token 控制集（≥128bit、每次启动轮换、恒定时间比对、401 不区分、0600）只活在「认证与授权」散文里，BR3.5 没有任何 NFR 子号行承载，traceability 的 NFR7 行无处可指——阶段规范要求「每个详细需求继承 inception NFR 编号并加子号」且 OK 行 target 指向 NFRx.y/T# | 二选一并保持一致：为 NFR2/NFR3 落子号行（如 NFR2.1 通道侧收录时限/扩展即时失败、NFR3.1 缩略图收录时同步生成）并让 traceability target 引用行 ID + T#；或改 N/A 并把归属理由写实。同时把 token 控制集收编为一条子号行（如 NFR7.7）并更新 NFR7 行 target | New |
| R-03 | Minor | security-requirements.md「威胁考量·token 泄露面」（L21）+ tech-stack-decisions.md T5/T7 | 威胁考量承诺的 channel.json 落盘安全属性（0600、原子写、启动即换、退出即删）在 T7/验证方式中零锚点——服务端测试用「注入合成 token」绕开了真实写路径，0600 权限明明可用 FileManager posixPermissions 断言却未列入；且 App Group 容器在 XCTest 上下文的可达性依赖 entitlements（T5 把 group id 落地推迟到 code-gen）与主应用沙盒前提，这一前提无人在本阶段钉死，若不可达通道将静默 degraded | T7 增补 channel.json 生命周期断言（经可注入容器路径：0600、原子写、重启轮换、退出删除），并在 T5 或威胁考量注明 App Group 可达性的前提（沙盒/entitlement）与失败即 degraded 的可观测呈现 | New |
| R-04 | Minor | traceability.json NFR6 行（L11） | NFR6 的 N/A 理由站不住：ShareExtension 按 T6 自绘失败态 UI（失败原因文案 +「打开 Curator」按钮 + 成功 ✓ 自动关），这是本单元自有的最小可访问性面（VoiceOver 语义、键盘激活），「无自绘复杂控件」≠「无可访问性面」，简单控件同样有默认语义是否被减损的问题 | 把 NFR6 改为 OK 并落一条最小行（如 NFR6.2：扩展失败态按钮/文案保留系统默认可达性语义，不自绘减损），或改写 N/A 理由明确承认默认语义基线并把验证归入扩展实现验收 | New |
| R-05 | Minor | security-requirements.md NFR7.6 行（L17）+ tech-stack-decisions.md T2（L11）vs functional-design/rules.md BR3.10 | 「multipart 白名单字段解析（payload/image）」与 BR3.10「body/title/favicon 暂存 CaptureMultipart + Pulse 留痕、C2 增补落地后字段进编排」存在实现级张力：按 T2 字面把解析白名单做成仅 payload/image（其余部件丢弃），BR3.10 的暂存/留痕与增补落地后的字段承接都无法实现；且完全未知的 multipart 部件（白名单外、扩展字段外）处置未定义 | 在 NFR7.6/T2 写明解析容忍集 = payload/image/body/title/favicon（行为白名单仍只有 payload→编排、image→限额校验），未知部件忽略不报错且绝不持久化；白名单扩展名清单收敛掉「等」（枚举封闭集） | New |
| R-06 | Minor | tech-stack-decisions.md T7（L15） | 「恒定时间比对行为面」不可直接转为 XCTest 断言：时间不变性在单测中不可可靠计时断言，实现者拿到该锚点无法落测试 | 改为可执行形态：对比较函数做等值正确性/长度不敏感的输入输出断言，恒定时间属性标注为代码评审级约束（或注入可控时钟的近似断言），从「断言」清单中移除不可测措辞 | New |
| R-00 | Major | aidlc/spaces/default/intents/261026-unified-library/construction/u3-capture-channels/nfr-requirements/security-requirements.md > review findings table | The reviewer's findings table could not be read, so its rows are not listed here: aidlc/spaces/default/intents/261026-unified-library/construction/u3-capture-channels/nfr-requirements/security-requirements.md: invalid finding ID "ID" | Address the reviewer's findings as written below this table. | Unresolved |

**The reviewer's findings, as written:**

> #### Prior findings
>
> | ID | Severity | Location | Finding | Required action | Status |
> |---|---|---|---|---|---|
> | R-01 | Major | security-requirements.md NFR5.2 行 + tech-stack-decisions.md T7/验证方式 | NFR5.2 无任何验证锚点（degraded 启动、进程内收录不受影响、扩展失败即时呈现均不在 T7 覆盖内），且 ShareSubmission 缺少使其可测的注入接缝 | 补 degraded 注入断言与进程内直调照常断言；为 ShareSubmission 声明可注入接缝（T7 显式声明亦可） | Resolved |
> | R-02 | Major | traceability.json NFR2/NFR3 行 + security-requirements.md「认证与授权」节 | NFR2/NFR3 OK 行无本阶段 NFRx.y/T# 锚点；token 控制集（BR3.5）无子号行承载，traceability 无处指 | 为 NFR2/NFR3 落子号行或改 N/A；token 控制集收编为子号行并更新 NFR7 target | Resolved |
> | R-03 | Minor | security-requirements.md「威胁考量·token 泄露面」+ tech-stack-decisions.md T5/T7 | channel.json 落盘属性（0600/原子写/轮换/删除）零断言；App Group 可达性前提（沙盒/entitlement）未钉死 | T7 增补目录生命周期断言（可注入容器路径）；T5 或威胁考量注明前提 | Resolved |
> | R-04 | Minor | traceability.json NFR6 行 | NFR6 N/A 理由站不住：ShareExtension 自绘失败态 UI 有最小可访问性面 | 改 OK 并落最小行（系统控件默认语义基线），或改写 N/A 理由 | Resolved |
> | R-05 | Minor | security-requirements.md NFR7.6 行 + T2 vs rules.md BR3.10 | multipart 白名单（payload/image）与 BR3.10 扩展字段暂存语义有实现级张力；未知部件处置未定义；扩展名白名单含「等」未收敛 | 写明解析容忍集与未知部件处置（不报错不持久化）；扩展名白名单枚举封闭集 | Resolved |
> | R-06 | Minor | tech-stack-decisions.md T7 | 「恒定时间比对行为面」不可直接转 XCTest 断言（时序不可靠计时） | 改为行为等价断言，时序性质由实现约定承载 | Resolved |
>
> #### New findings
>
> | ID | Severity | Location | Finding | Required action | Status |
> |---|---|---|---|---|---|
> | R-07 | Minor | tech-stack-decisions.md T7（L15）vs security-requirements.md NFR6.2 行（L18） | T7 声称「覆盖安全需求全部行（…NFR6.2…）」但 ①-⑤ 无任何一项锚定 NFR6.2（VoiceOver 可读静态文本/系统按钮/全键盘可达是视图级属性，XCTest ①-⑤ 均不触及），NFR6.2 行与 traceability NFR6 行也未声明验证归处——修复引入了覆盖声明与锚点枚举的内部不一致 | 在 NFR6.2 行内注明验证归 code-gen 扩展实现（视图级检查/人工可达性验收），并把 T7 的「覆盖全部行」措辞收窄为 ①-⑤ 实际覆盖的行集（NFR6.2 显式豁免） | New |
> | R-08 | Minor | tech-stack-decisions.md T7 ③④（L15）+ T5 前提段（L13） | 服务端侧测试接缝未钉：③ 的目录文件断言在 XCTest 上下文的路径来源未说明——App Group 容器解析依赖 test host 携带 entitlements（macOS 单测可 hostless 运行），T5 前提只覆盖主应用/ShareExtension 两 target，未含测试 target，也无服务端目录写入的基路径注入位；④「占用端口强制 start 失败」未说明如何击穿 BR3.4 的换端口有限重试（需把注入端口钉死跨重试或注入恒占用端口供给器），否则 degraded 断言不可靠 | T7 ③④ 补一句接缝口径：目录写入侧注入基路径（或声明测试 host 带 entitlement），degraded 注入以固定端口跨重试耗尽为机制 | New |
> | R-09 | Minor | security-requirements.md NFR5.2 行接缝口径（L17）+ NFR7.7 行（L19） | 「仅回环」断言的观察点未钉：声明的两接缝中 directoryReader 有类型而 submitter 形状未指定——若 submitter 只收 payload（URL 构造封装其内），注入后真实 URL 构造不可观察，「非回环目的地零请求」无法断言；NFR7.7 写「endpoint 接缝」与 NFR5.2 声明的接缝集也不同名 | 钉死 submitter 形状为（构造后的 endpoint URL + 载荷）入参（或另设 endpoint 构造接缝），使测试替身可捕获 URL 断言 host=127.0.0.1 | New |
> | R-10 | Minor | security-requirements.md「威胁考量·路径穿越」（L26） | R-05 的次级修复项未做：扩展名白名单仍写「png/jpg/jpeg/webp/gif/heic 等」，封闭集未枚举，「白名单归一 .bin」测试的边界集悬空（对哪些扩展名放行、其余归 .bin 无权威清单，code-gen 只能自行取集） | 在该处或 T7 ② 枚举封闭白名单集（与 code-gen 共享同一常量） | New |

### Summary

第 2 轮复检（revision review）。两个 Major 均确认修复：R-01——NFR5.2 行内钉死 directoryReader/submitter 双注入接缝口径（含 nfr-design/code-gen 落地归属），T7 新增 ④degraded 注入+进程内直调照常、⑤五路失败态即时呈现，锚点可执行；R-02——新增 NFR2.3/NFR3.4/NFR7.9 三行，traceability 全部 OK 行均落到 NFRx.y，NFR4/5/7 并附 T7 序号锚点，token 控制集（含 0600/轮换/退出删除）收编入 NFR7.9。四个 Minor 亦实质修复：T7③ 目录生命周期断言 + T5 前提钉死（R-03）；NFR6 改 OK + NFR6.2 最小行（R-04）；NFR7.8 三层口径（部件白名单/未知部件忽略不 400/payload JSON 内部未知键按 BR3.10 暂存）比第 1 轮表述更贴合 C4 事实——body/title/favicon 本就是 payload JSON 内部键而非独立部件（R-05 主体）；NFR7.9 改为 401 字节级不可区分的行为等价断言、时序归实现约定（R-06）。另核实：主动披露并修复的 NFR7.5/7.6 与 u4 撞车改号（7.7/7.8/7.9）在全部存活制品中无陈旧引用、新子号 2.3/3.4/6.2/7.7-7.9 与文件头登记的全局占用清单内部一致（兄弟能力目录按硬边界未开启，以登记清单与首轮已知信息交叉验证为准）；无 TBD 残留。

新发现 4 项均为 Minor（R-07 T7 覆盖声明把无法由 ①-⑤ 锚定的 NFR6.2 也计入；R-08 服务端目录断言的测试路径来源与 degraded 击穿重试机制未钉；R-09 submitter 接缝形状未指定致「仅回环」缺观察点；R-10 扩展名白名单「等」未收敛），都是一句话级别的收口，不阻塞 code-gen 落地。Verdict: READY。
