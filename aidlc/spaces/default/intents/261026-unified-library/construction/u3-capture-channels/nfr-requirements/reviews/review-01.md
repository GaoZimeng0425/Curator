## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30
**Iteration:** 1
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

### Summary

第 1 轮对抗式评审（nfr-requirements，u3-capture-channels）。做得扎实的部分：Q1=A 零依赖路线属实（Network.framework/AppKit/CGImageSource/FileManager 均系统框架，Kingfisher/Pulse 为既有依赖且在两处集成点代码中得到印证）；子号 NFR4.5/4.6/5.2/7.5/7.6 与兄弟单元已用编号（NFR4.1-4.4、NFR5.1、NFR6.1、NFR7.1-7.4，依共享 inception 编号体系核对）无冲突；NFR4.5/4.6/7.6 与 BR3.1/3.2/3.6/3.10 及错误矩阵逐条对得上且锚点可执行；威胁定位诚实自洽——token 非进程级边界、回环+0600 用户级隔离（交叉用户攻击者拿不到 token）、无 TLS 明文回环在 ADR-002 本地信任模型（本机同用户进程出模型）下无增益、DoS 收敛论证成立；无 TBD 残留，C2 增补开放项有明确的落地前忽略语义。

不 READY 的两个 Major：其一，NFR5.2 是安全需求表中唯一零验证锚点的行——degraded 路径、进程内收录不受影响、扩展失败即时呈现均不在 T7/验证方式覆盖内，且扩展侧缺少使其可测的注入接缝；其二，traceability 的 NFR2/NFR3 OK 行与 token 控制集（BR3.5）均未按阶段契约落在任何 NFRx.y 子号行上，OK 覆盖缺乏本阶段制品锚点。四个 Minor 涉及 channel.json 安全属性无测试锚点与 App Group 前提未钉死、NFR6 N/A 理由不成立、multipart 白名单与 BR3.10 暂存语义的表述张力、恒定时间比对锚点不可测。修复均为局部增补/改写，不动摇整体架构与选型。
