# Build and Test Summary — 261122-android-viewer（零单元，express / Minimal）

## 总体构建状态与前置

- macOS：build.sh 全流水线本会话全绿（code-generation Step 6）；本阶段无 macOS 源变更。
- Android：`assembleDebug` 成功，24MB debug APK；JDK=Homebrew OpenJDK 17（JAVA_HOME 注入），SDK=~/Library/Android/sdk。
- Minimal 策略：不生成额外 integration/performance/security 测试说明文件（单测已按计划交付并全部执行）。

## 测试类型盘点

- Swift 契约单测（XCTest）：335 条全量（含新增 RemoteReadTests 16 条），build.sh 门 A 执行。
- Android 单测（JUnit4 + MockWebServer）：21 条，本阶段执行全绿（首跑 2 败 → in-stage 修复 → 复跑全绿，详见 test-results.md）。

## 每单元覆盖预期

零单元（express）：整体覆盖见 Target Verification Matrix（TVM-1~8），全部 Met / N/A（CI 行）。

## Target Verification Matrix

见 `test-results.md` 终版矩阵（TVM-1~7 Met；TVM-8 CI 义务 N/A——本计划不跑 CI Pipeline）。

## 就绪评估

- **build-ready**：✅ 双端构建成功（macOS 全流水线绿；Android assembleDebug 绿）。
- **test-ready**：✅ 计划内全部单测执行通过（Swift 335/335 有效、Android 21/21）。
- **deployment-ready**：条件就绪——APK 已产出可 sideload；上线链路（部署流水线/发布/观测）由后续 Operation 阶段处理；真机全链路（扫码-浏览-详情-搜索-B 站-原文-pad 双栏）待用户眼验。

## 已知限制与遗留

1. 真机眼验未做（UI 效果按仓库纪律由用户在检查点眼验）——含 B 站 av 形态回退外链行为（OQ3）。
2. `usesCleartextTraffic="true"` 全局放开明文（debug 自用可接受；release 前应收紧 networkSecurityConfig 到 100.64.0.0/10）。
3. Android 依赖无 CI 扫描（无 CI 环境，依赖版本为构建时锁定的稳定版）。
