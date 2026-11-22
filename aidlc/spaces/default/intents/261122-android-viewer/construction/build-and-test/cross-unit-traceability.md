# Cross-Unit Traceability — 261122-android-viewer（build-and-test）

> 来源：`aidlc engine sensor-traceability --stage build-and-test`（修复 traceability.json 目标文件路径后实测 pass: true, uncovered: []）。

## 判定：PASS（全量覆盖，无 uncovered 元素）

传感器输出：`{"pass":true,"uncovered":[],...}` —— 18 条 ID 全部覆盖。

## 逐 ID 覆盖

| ID | 覆盖 | 构建单元 | 目标文件 |
|----|------|---------|---------|
| FR1.1 | ✅ | code-generation | Curator/RemoteRead/RemoteReadServer.swift |
| FR1.2 | ✅ | code-generation | Curator/RemoteRead/RemoteReadRouter.swift |
| FR1.3 | ✅ | code-generation | Curator/RemoteRead/RemoteReadModels.swift |
| FR1.4 | ✅ | code-generation | Curator/RemoteRead/RemoteReadPairing.swift |
| FR1.5 | ✅ | code-generation | Curator/Wiki/WikiLibrary.swift |
| FR2.1 | ✅ | code-generation | android/.../ui/library/LibraryScreen.kt |
| FR2.2 | ✅ | code-generation | android/.../ui/detail/DetailScreen.kt |
| FR3.1 | ✅ | code-generation | android/.../ui/search/SearchScreen.kt |
| FR4.1 | ✅ | code-generation | android/.../ui/common/ItemRow.kt |
| FR5.1 | ✅ | code-generation | android/.../ui/detail/WebViews.kt |
| FR6.1 | ✅ | code-generation | android/.../ui/detail/WebViews.kt |
| FR7.1 | ✅ | code-generation | android/.../ui/connect/ConnectScreen.kt |
| FR7.2 | ✅ | code-generation | android/.../ui/common/ErrorPane.kt |
| FR8.1 | ✅ | code-generation | android/.../ui/AppRoot.kt |
| NFR1 | ✅ | code-generation | Curator/RemoteRead/RemoteReadEngine.swift |
| NFR2 | ✅ | code-generation | Curator/RemoteRead/RemoteReadServer.swift |
| NFR3 | ✅ | code-generation | android/.../data/LibraryRepository.kt |
| NFR4 | ✅ | code-generation | Curator/RemoteRead/RemoteReadEngine.swift |

反向 N/A（不映射单条 FR）：android/ Gradle 脚手架（计划 Step 7 前置）、CuratorTests/RemoteReadTests.swift（契约用例资产，已由 build.sh 门 A 执行全过）。

## uncovered 元素

无。
