# Practices Discovery 访谈问卷 — 261118-bilibili-capture(重跑)

> **重跑模式**:既有已确认基线(aidlc/spaces/default/memory/team.md,2026-10/11 unified-library 意图访谈确认,五节全有)作为默认起点;基线四节(Way of Working / Walking Skeleton / Deployment / Code Style)维持默认,措辞按 2026-11-18 全量重扫 CodeKB(commit d61cc06)与 git 历史核正。**无开放问题**——唯一实质漂移已有用户裁定,记录如下,不再开放提问。

## Q1(唯一漂移). Testing Posture 执行口径:基线访谈(tdd + 合并前本地跑全量测试)与仓库根 AGENTS.md(2026-11-12 用户亲写:默认不跑任何测试)冲突,以何为准?

- 背景:基线 team.md `## Testing Posture` 由 2026-10/11 访谈确认(Methodology=tdd,合并前本地运行全部测试并报告覆盖率);仓库根 AGENTS.md「测试纪律」节(2026-11-12,晚于访谈)裁定相反口径:用户不明确说跑就不跑任何测试(单测 + e2e/UI 皆然),验证=xcodegen generate + xcodebuild build 编译通过,界面用户眼验;背景是未签名 Debug 测试宿主触发「文稿」授权弹窗与历史环境红绿噪音。
- [Answer]: 按 AGENTS.md(2026-11-12):默认不跑测试,点名才跑;验证=build+眼验
- 处理:team-practices.md `## Testing Posture` 按此重写(Methodology 取 custom,Methodology evidence 写明「测试写而不自行执行」的现实与两处执行出口:用户点名 / build.sh 发布门);build.sh 内联双栈门(含测试门)正式发布必跑为 project.md 层既有规则(2026-11-01 learned),与 AGENTS.md 口径不冲突,继续有效。
