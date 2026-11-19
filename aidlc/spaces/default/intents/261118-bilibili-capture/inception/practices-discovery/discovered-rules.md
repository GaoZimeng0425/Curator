# Discovered Rules — Curator(Practices Discovery 重跑 2026-11-18)

> 只收人类明说的硬约束。来源:project.md 既有 NEVER/ALWAYS 的**现行有效子集**重述(过时的不带入;与 project.md 既有条目并存、不逐字重复)+ 仓库根 AGENTS.md(2026-11-12 用户亲写)的测试执行口径。build.sh 内联双栈门必跑的既定规则已存在于 project.md `## Testing Posture`(learned 2026-11-01),此处不重复收录。将 append 进 project.md。

## Mandated

- ALWAYS 为收录、解析、归位、查询、MCP 语义的行为变更同步增补或更新契约测试用例——改行为必改/增测试,不允许只改实现;Swift 侧落 `CuratorTests/`,extension 侧落 `extension/tests/`(Vitest)(证据:Swift 251 用例 + Vitest 49 用例即以此方式钉住三源格式、收录契约、通道语义与 MCP 行为,CodeKB `code-quality-assessment.md`;project.md 既有 ALWAYS 的现役核正版——范围从旧「解析/归并/收件箱」扩到现役收录/归位/MCP 面) (affirmed 2026-11-18,基线 2026-10-27)

- ALWAYS 测试用临时目录注入隔离磁盘副作用、用 bundle fixtures 提供输入,测试不得污染真实容器或用户数据(证据:CodeKB `code-quality-assessment.md`「临时目录注入替代真实容器(沿 u3 惯例);fixture 驱动(Fixtures/ 5 个真实格式日报 md)」;project.md 既有 ALWAYS「UserStateStore(inMemory: true) 隔离 SwiftData」的现役核正版——SwiftData 已退役,隔离手段换为临时目录注入,原则不变) (affirmed 2026-11-18,基线 2026-10-27)

- ALWAYS 条目身份与判重 key 从 `URLNormalizer` 归并后的 canonicalKey 恒定推导(SHA256 前 4 字节 = 8 位 hex id);任何归一化/key 推导的变更必须附带存量条目 id 稳定性与判重连续性的评估(证据:CodeKB `business-overview.md`「同一 URL 重复收录不建新条目(URLNormalizer 归并协议/www/尾斜杠/.git/大小写后 SHA256 前 4 字节)」、`architecture.md` Key Design Decisions #1「id 从 canonicalKey 恒定推导,move 不断链」;project.md 既有 ALWAYS「URLNormalizer.key 挂载 + SwiftData 迁移评估」的现役核正版——SwiftData 状态层已退役,需评估的对象换成文件树存量条目的 id/判重连续性) (affirmed 2026-11-18,基线 2026-10-27)

- ALWAYS 通过修改 `project.yml` 后重新生成工程(`xcodegen generate`)来变更构建配置(target、依赖、scheme、签名等);动了文件/目录结构后同样先 `xcodegen generate`(证据:CodeKB `dependencies.md`、`project.yml` 为构建配置唯一事实来源,`Curator.xcodeproj/project.pbxproj` 与 `Curator.xcscheme` 均为 XcodeGen 生成物;AGENTS.md 2026-11-12 验证口径) (affirmed 2026-11-18,基线 2026-10-27)

- ALWAYS 以 `xcodegen generate` + `xcodebuild build` 编译通过作为改代码的验证口径;界面效果由用户在检查点眼验,不自测 UI(来源:仓库根 AGENTS.md「测试纪律」,2026-11-12 用户指令亲写;CodeKB `code-quality-assessment.md`「测试纪律」节同口径在案) (affirmed 2026-11-18)

## Forbidden

- NEVER 用户不明确点名就运行任何测试——单测(`xcodebuild test` 的 CuratorTests)与 e2e/UI 测试(CuratorUITests / XCUI)都包括在内;有测试需求时先问用户(来源:仓库根 AGENTS.md「测试纪律」原文,2026-11-12 用户指令亲写;背景:测试宿主是未签名 Debug 构建,跑单测会触发「文稿」文件夹的系统授权弹窗,且历史上自行跑测试产生过环境红绿噪音) (affirmed 2026-11-18)

- NEVER 绕过 `FileStore` 直写/直删资料库文件树,或在 `FileStore` 之外另建第二事实来源——磁盘上的 markdown 文件树是唯一事实来源,一切写路径收口 `FileStore`(同卷 tmp+rename 原子写;删除 = 废纸篓);资料库只经应用修改(界面 / MCP / 扩展收录都走 `WikiLibrary`),应用不轮询、不监听外部文件变更(证据:`Curator/Wiki/FileStore.swift` 头注释「文件树存储(事实来源唯一写盘面)……md 原子写……删除=移入废纸篓」、`Curator/Wiki/WikiLibrary.swift` 头注释「资料库运行时(文件树事实来源)……所有落盘经 FileStore(原子写)。资料库只经应用修改」、CodeKB `business-overview.md`「资料库只经应用修改(2026-11-14 用户裁决)」;project.md 既有 NEVER「写三本手册的 md 文件」的现役核正版——md 只读事实源原则延续,证据从旧 `LibraryStore.swift` 头注释改指现役 FileStore/WikiLibrary) (affirmed 2026-11-18,基线 2026-10-27)

- NEVER 删除、跳过(skip)或放宽既有 XCTest / Vitest 用例与 fixture 断言来让变更变绿——契约红灯时修实现或升级契约,不得削弱契约(证据:CodeKB `code-quality-assessment.md` fixtures 策略与契约测试形态;AGENTS.md 2026-11-12 同向重申「不得跳过/放宽用例」;project.md 既有 NEVER 的现役核正版,范围并入 extension 侧 Vitest) (affirmed 2026-11-18,基线 2026-10-27)

- NEVER 直接编辑 `Curator.xcodeproj/project.pbxproj` 或 `Curator.xcscheme`——它们是 XcodeGen 生成物,手工修改会被下次生成覆盖(证据:CodeKB `dependencies.md`;仓库根 `project.yml` 为构建配置唯一事实来源;与上方 ALWAYS「经 project.yml 变更构建配置」成对) (affirmed 2026-11-18,基线 2026-10-27)

<!-- 未带入(过时):project.md 既有 NEVER「破坏收件箱『邮件契约』语义」——收件箱视图与 UserStateStore 快照语义已随旧 SwiftData 架构退役(CuratorTests.swift:286 退役记录:ADR-005 / Q1=A,testInboxVisitListKeepsReadItems 随收件箱视图退役删除),现役架构无此语义面。 -->
