# Test Results — 261122-android-viewer（Build and Test）

## 构建状态

- **macOS**：SUCCESS——本会话 code-generation Step 6 已跑完整 `./build.sh`（门 C/D/A 格式/静态/全量单测 → archive → DMG → 安装 → 冒烟 → 重启），全绿；本阶段未改 macOS 源码，不重复执行。
- **Android**：SUCCESS——`./gradlew assembleDebug` BUILD SUCCESSFUL；产物 `android/app/build/outputs/apk/debug/app-debug.apk`（24MB）。

## 测试结果

| 套件 | 总数 | 通过 | 失败 | 跳过 | 状态 |
|------|------|------|------|------|------|
| Swift 全量（build.sh 门 A，含 RemoteReadTests 16 条） | 335 | 334 | 0 | 1（环境跳过，既有） | ✅（code-gen Step 6 执行） |
| Android testDebugUnitTest（ConnectionPayloadTest 6 / RepositoryTest 6 / PaginationTest 4 / DtoTest 5） | 21 | 21 | 0 | 0 | ✅（本阶段执行，复跑后全绿） |

## 失败详情与处置（如实记录）

**首跑 2 failed（build-and-test 阶段第一次执行 Android 单测时暴露）：**

1. `DtoTest > parses search fixture ranked by server`（DtoTest.kt:72）
2. `RepositoryTest > items happy path passes paging params`（RepositoryTest.kt:69）

- **根因**：测试代码缺陷——JUnit4 的三参 `assertEquals` 签名是 **message 在首位** `assertEquals(message, expected, actual)`，两处误按 TestNG 习惯写成 message 在末位，导致「说明文字」被当作 actual 参与比较。**实现与契约本身均正确**（fixture 值、拦截器注入的 token 头都符合预期），纯断言调用次序错误。
- **处置**：in-stage 修复（失败阶梯 rung 1，第 1→2 次尝试内）——把说明文字移到首位参数，语义零变化、断言强度不降；复跑 21/21 全绿。全仓扫描确认仅此两处同类误用。
- **影响面**：仅两个测试文件的断言行；无生产代码改动；未触碰任何既有用例（NEVER 边界未破）。

## 覆盖率

- Swift：build.sh 门 A 开 `-enableCodeCoverage YES`（xcresult 留档，无阈值门；80% 为目标值，数值发布时人工查看）。
- Android：Minimal 策略不设阈值门；21 条用例全部执行通过。

## Target Verification Matrix（终版）

| Target ID | Source | Expected | Actual | Evidence | Owning Stage | Verdict |
|-----------|--------|----------|--------|----------|--------------|---------|
| TVM-1 NFR1 安全语义（token 恒定时间/401 同构/tailnet-only/零写端点） | requirements.md NFR1 | 契约用例全过 | 16/16 过 | build.sh 门 A（RemoteReadTests） | build-and-test | Met |
| TVM-2 NFR2 分页口径与内存投影 | requirements.md NFR2 | 分页钳制/边界钉桩 | 过（首/次/越界页用例绿） | RemoteReadTests + PaginationTest(4/4) | build-and-test | Met（真机流畅度由用户眼验，非自动化目标） |
| TVM-3 NFR3 错误态映射与可读错误 | requirements.md NFR3 | 401/404/500/不可达四态映射 | 6/6 过（含首跑修复） | RepositoryTest | build-and-test | Met |
| TVM-4 NFR4 无新增出网点 | requirements.md NFR4 | Mac 只读面纯入站 | 代码审查证实（GET-only、图片仅本地字节、远程 URL 端侧直载） | RemoteReadEngine/Router 源码审查 | build-and-test | Met（静态审查证据） |
| TVM-5 Android 单测执行 | unit-test-instructions.md | 21 条全过 | 21/21（首跑 19/21 → 修复 → 21/21） | gradle testDebugUnitTest 输出 | build-and-test | Met |
| TVM-6 Android debug 构建 | code-generation-plan Step 15 | BUILD SUCCESSFUL + APK | 24M APK 存在 | assembleDebug 输出 | build-and-test | Met |
| TVM-7 macOS 全流水线 | AGENTS.md 口径 | build.sh 全绿 | 本会话已执行全绿（335/0/1skip，安装+冒烟+重启）；本阶段无 macOS 源变更不重复跑 | code-generation Step 6 记录 | build-and-test | Met |
| TVM-8 CI 执行义务 | Testing Contract「CI before merge」 | — | — | — | — | N/A（the plan runs no CI Pipeline：本计划 ci-pipeline 为 SKIP，无 CI 环境） |

## Loop-Back Log

（无——未触发 loop-back；唯一失败按 rung 1 in-stage 修复。）
