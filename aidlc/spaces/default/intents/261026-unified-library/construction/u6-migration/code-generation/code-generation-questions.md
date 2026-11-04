# Code Generation Plan Approval

AI-DLC writes this file when it asks you to approve the plan. To answer here
instead of in chat, write your answer after `[Answer]:` and tell me in chat when you are done.

## Plan Approval

Approve the code plan for u6-migration?

- Builds: MigrationRunner（检测即迁+MigrationState 闭环+幂等重试+接受残余差异出口）、LegacyReportSource（DailyReportParser 退役封装只读）、LegacyStoreReader（可失败只读打开旧库，不继承 fatalError）、ItemDraftSource 注入位（C1 draft 增补，key 推导唯一入口）、Mi...
- Touches: 新建 `Curator/Migration/`（五源文件）+ `CuratorTests/MigrationRunnerTests.swift`（含 LegacyFixtures 合成旧库构造器）；改造 `CuratorApp.swift`（首启挂接+退役 DirectoryWatcher）；`SettingsView.swift`（移除报告根目录段）；既有 `UserSt...
- Tests: 约 18-22 个新 XCTest（全景十项：归并前后一致/孤儿保留/状态矩阵/损坏 md/哈希不变/幂等/完成标记/中断续跑/接受残余/可失败打开 + 退役零重扫 + key 一致性 + 零网络 import 扫描），TDD 红绿重构
- Already changed before you approved (14 files): Curator.xcodeproj/project.pbxproj, Curator.xcodeproj/xcshareddata/xcschemes/Curator.xcscheme, Curator/App/AppModel.swift, Curator/Theme/Design.swift, Curator/Views/Components.swift, Curator/Views/GalleryView.swift, Curator/Views/MainSplitView.swift, Curator/Views/ProjectCard.swift, Curator/Views/ProjectDetailView.swift, Curator/Views/ProjectListView.swift (and 4 more).

Full plan: aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/code-generation/code-generation-plan.md
Test instructions: aidlc/spaces/default/intents/261026-unified-library/construction/u6-migration/code-generation/unit-test-instructions.md

[Approval Fingerprint]: sha256:v3:973343d504ee0fd0e49aa59a196d8aad70b76c5cf296870a58d8f9ceb420f7da
[Planned Source]: a64c85a1e8ee227e9a7a94ea57008da9d1b2393908dbb30d461517297624e657

- A. Approve Plan
- B. Request Changes
- C. I'll edit the files

[Answer]: A. Approve Plan
