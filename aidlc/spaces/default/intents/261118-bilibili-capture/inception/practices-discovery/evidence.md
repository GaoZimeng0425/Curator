# Evidence — Practices Discovery 重跑(2026-11-18,commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`)

## 各来源与所读内容

### 1. 既有基线(aidlc/spaces/default/memory/)
- **team.md**(2026-10/11 unified-library 意图访谈确认,五节全有):Way of Working=单主干 squash 合入 main(Q1=A);Walking Skeleton=ON(Q2=A);Testing Posture=tdd + 合并前本地全量测试 + 80% 行覆盖率目标(Q3=B、Q4=A);Deployment=本地构建打包(Q5=X 自定义,时为「参照 NemoNotch、待落地」);Code Style=SwiftFormat 管格式 + SwiftLint 管规则(Q6=B,时为「配置待落地」)。全文通读,作为默认起点。
- **project.md**:既有 NEVER ×4 + ALWAYS ×4(注:派发简报称「五条 NEVER」,实际盘点为四条)+ Testing Posture learned 条目(build.sh 内联双栈门必跑,2026-11-01)+ Corrections ×6(2026-11-01,含 UITests 偶发红处理、build.sh 两条陷阱等)。
- **org.md**:框架默认(trunk-based squash to main;Testing Posture 需显式 Methodology/Ordering 字段),用于核对基线与框架的一致性。

### 2. CodeKB(aidlc/spaces/default/codekb/Curator/,2026-11-18 全量重扫,均标 commit d61cc06)
- **architecture.md**:现行架构=单体应用 + 本地回环服务面;**文件树即数据库(替代 SwiftData 旧架构)**;一切写路径收口 FileStore;Key Design Decisions #1(id 从 canonicalKey 恒定推导,move 不断链)、#6(Xcode 27 签名绕行)。
- **code-quality-assessment.md**(重点):测试形态(Swift 30 文件 251 用例 + UI lite audit 6 + Vitest 49);**测试纪律(AGENTS.md 2026-11-12 用户指令)同口径在案**;Lint/Format 配置明细(.swiftformat / .swiftlint.yml / eslint+prettier);CI/CD 节(build.sh 五门 + 发布流水线 + --skip-gates 限定);技术债(旧 SwiftData 层 ~3.2k 行待退役等)。
- **code-structure.md**:目录组织、enum 命名空间、@Observable 注入、依赖单向(视图不碰 FileStore)、中文「为什么」注释模式。
- **business-overview.md**:md 文件即事实来源、「资料库只经应用修改(2026-11-14 用户裁决)」、URL 判重协议、冒烟自检参数。
- **technology-stack.md / dependencies.md**:Swift 6.0 严格并发配置;SPM 依赖 4 项(Kingfisher/Pulse/swift-cmark/swift-log)+ npm 依赖;build.sh 流水线与版本取值;共源关系(ShareExtension)。

### 3. git 历史(自行查看)
`git log --oneline -30`:2026-11 后关键提交——`5dfea05`「docs: AGENTS.md 测试纪律——默认不跑任何测试」、`450914b`/`f5b4180`「style: swiftformat 门 C 全量练习/对齐」、`842ddaa` 基线快照、`e9b9d7f` unified-library 骨架先行、`f0720a4` 起的 20+ 功能提交全部直落 main;`d61cc06` aidlc 审计流水入库。辅助核实:`git log --merges` 计数 **0**;`git branch -a` = main + refactor/native-ui,后者无 main 之外提交(已包含于 main);`.github/workflows` 不存在;全仓库 TODO/FIXME/HACK 计数 **0**。

### 4. 代码实测(抽查)
- `Curator/Wiki/FileStore.swift` 头注释:「文件树存储(事实来源唯一写盘面)……md 原子写(同卷 tmp+rename)……删除=移入废纸篓」。
- `Curator/Wiki/WikiLibrary.swift` 头注释:「资料库运行时(文件树事实来源)……所有落盘经 FileStore(原子写)。资料库只经应用修改(界面 / MCP / 扩展收录都调本类)……不轮询、不监听文件」。
- `CuratorTests/CuratorTests.swift:286` 退役记录:「(ADR-005 / Q1=A)testInboxVisitListKeepsReadItems 随收件箱视图退役删除」——收件箱邮件契约 NEVER 过时的直接证据。
- `.swiftformat`(2026-10-28)、`.swiftlint.yml`(2026-10-30)、`build.sh`(2026-11-17,可执行)存在;build.sh 头 60 行实读:五门结构、版本取值、IDENTITY=octok-dev、--skip-gates 限定注释均在案。
- UserStateStore 残留仅在旧层(AppModel/Stores/Migration/LegacyStoreReader + 对应测试),现役链路零依赖(CodeKB dependencies.md 同口径)。

### 5. 仓库根 AGENTS.md(2026-11-12 用户亲写)
见下节裁定引用。

## 访谈裁定(重跑模式:唯一实质漂移,已裁定,未再开放提问)

**Testing Posture 执行口径冲突**:基线 team.md(访谈 Q3=B/Q4=A)确认 tdd、合并前本地跑全量测试并报告覆盖率;仓库根 `AGENTS.md`(2026-11-12,晚于访谈)裁定相反的执行口径。用户最新指令裁定以 AGENTS.md 为准。原文引用:

> - **用户不明确说跑,就不跑任何测试**——单测(`xcodebuild test` 的 CuratorTests)与 e2e/UI 测试(CuratorUITests / XCUI)都包括在内。
> - **e2e / UI 测试尤其如此**:只有用户明确点名要跑,才可以跑;默认一律不碰。
> - 改代码的验证口径:动了文件/目录结构后 `xcodegen generate`;`xcodebuild build` 编译通过即可。界面效果由用户在检查点眼验,不自测 UI。
>
> 背景:测试宿主是未签名 Debug 构建,跑单测会触发「文稿」文件夹的系统授权弹窗;且历史上自行跑测试产生过环境红绿噪音。有测试需求时先问用户。

处理:team-practices.md `## Testing Posture` 按此重写(Methodology 取 custom,如实记录「契约测试写而不自行执行、执行收口发布门/用户点名」);build.sh 内联双栈门(含测试门)必跑为 project.md 层既有规则(2026-11-01),与 AGENTS.md 不冲突——前者约束**正式发布时**的门禁执行,后者约束**日常开发中** agent 不得自行跑测试。

## 基线与现状的其它漂移(措辞核正,不改裁定)

1. **架构换代**:基线 Walking Skeleton 的「两条数据通道(md 事实来源 + SwiftData 用户状态)」已过时——现行「文件树即数据库」,SwiftData 为待退役遗留层(~3.2k 行)。team-practices 措辞已核正;project.md 既有 ALWAYS「UserStateStore(inMemory:) 隔离」「URLNormalizer.key + SwiftData 迁移评估」两条以现役核正版重述进 discovered-rules。
2. **收件箱邮件契约退役**:NEVER 不带入(CuratorTests.swift:286 退役记录,ADR-005)。
3. **build.sh 从「待落地」到「已落地」**:Deployment 措辞从「参照 NemoNotch、取值自定」核正为现行五门 + archive→codesign→DMG→/Applications→冒烟→重启的完整流水线,IDENTITY=octok-dev 在案。
4. **SwiftFormat/SwiftLint 从「待落地」到「配置已落地」**:Code Style 措辞核正,含具体配置取值与「迁就存量风格」校准哲学;extension 侧 eslint+prettier 一并纳入。
5. **依赖面扩大**:基线「唯一第三方 Kingfisher」过时——现 SPM 4 项(Kingfisher/Pulse/swift-cmark/swift-log)+ npm 生产依赖 readability;「新增依赖属访谈级决策」维持。
6. **Way of Working 佐证刷新**:基线「全库仅 3 个提交、aidlc/ 未入库」过时——现 30+ 提交全直落 main、零 merge、aidlc/ 已入库;本地 refactor/native-ui 分支引用无独有提交(已包含于 main),不构成对单主干裁定的反证。

## 未决不确定性

1. **80% 覆盖率目标 vs 无阈值门的落差**:访谈 Q4=A 确认 80% 行覆盖率为目标门槛,但现行 build.sh 只开 `-enableCodeCoverage YES` 留档、无最低阈值(CodeKB 明示「无最低阈值门」)。本次处理:保留 80% 为目标值(affirmed,未重新提问),现状落差如实记录;是否在 build.sh 加阈值门留待后续意图/发布实践裁定,不构成本阶段阻塞。
2. **旧 SwiftData 遗留层退役时机**:CodeKB 改进机会 #1(~3.2k 行 + AppModel.swift 死代码),尚未有用户裁定;不属 Practices Discovery 范畴,记录备查。
3. **Walking Skeleton 验证命令的正式取值**:端到端验证命令仍为候选(`xcodebuild test -scheme Curator` 或冒烟 `--curator-dump-stats --curator-autoquit`),按流程留待 Construction 阶段人批——且其执行受 AGENTS.md 测试纪律约束(默认不自行跑)。
