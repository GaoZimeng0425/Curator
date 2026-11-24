# Test Results — Android 分享收录 + 手机分类（含 2026-11-23 增补批次）

> 执行日：2026-11-23（本地）。执行出口：build.sh 发布门（用户 2026-11-21 既定授权）+ 门 B Android（FR6.1 用户新裁决内化进流水线）。

## 构建状态（增补批次终版）

`./build.sh` 全量 **exit 0**：门 C/D → 门 A **354 条 0 失败**（1 环境跳过；含增补批 RemoteReadBrowseFaceTests 8 条首跑）→ 门 A′ extractor tsc → 门 A″ vitest → **门 B Android 首跑全绿（assembleDebug + testDebugUnitTest，34 条 0 失败，含 ConnectionPayloadTest 增 4 例）** → Release archive → 自签 → DMG → 装 /Applications（0.2.0 build 39）→ 冒烟 → 重启。

## 测试结果（终版）

| 套件 | 总数 | 失败 | 跳过 | 状态 |
|------|------|------|------|------|
| Swift 门 A 全量（CuratorTests，含写面 11 + 浏览面 8 新用例） | 354 | 0 | 1（环境） | ✅ |
| extractor vitest（门 A″，未触碰回归） | 9 | 0 | 0 | ✅（覆盖 86.04% 留档） |
| Android 单测（门 B 首跑：ShareContentMapper 5 + DtoWriteFace 4 + ConnectionPayload 增 4 + 既有 21） | 34 | 0 | 0 | ✅ |

## 失败趟记录（如实，全部环境残留非代码缺陷）

| 趟 | 现象 | 根因 | 处置 |
|---|---|---|---|
| （前批）第 1 趟 | 门 A 红：images 端点 404≠200 | 测试 fixture 漏传 image 引用（实现无缺陷） | makeItem 补参，重跑绿 |
| （增批）第 1 趟 | 门 A「database is locked」 | 钩子停摆期遗留 xcodebuild test 进程（PID 22264）占构建库 | pkill + 清 stale xcresult |
| （增批）第 2 趟 | 门全绿、archive 撞锁 | 更早中断的 archive 进程（PID 32047）仍持有 ArchiveIntermediates | 清 Curator 相关构建进程与 stale 产物，第 3 趟全绿 |

## Target Verification Matrix（终版）

| Target ID | Source | Expected | Actual | Evidence | Owning Stage | Verdict |
|-----------|--------|----------|--------|----------|--------------|---------|
| TVM-1 NFR1 写面安全（token/401 同构/通道头/体积闸门） | NFR1 | 契约用例过 | RemoteReadWriteFaceTests 11 绿 | xcresult | build-and-test | Met |
| TVM-2 NFR2 5s 预算/500-已入库如实呈现 | NFR2 | 用例+代码路径 | 门 A 绿 + SharePanel 文案 | 测试+审查 | build-and-test | Met |
| TVM-3 NFR3 零队列零缓存零重试 | NFR3 | 架构证实 | 瞬态提交无队列 | 代码审查 | build-and-test | Met |
| TVM-4 NFR4 既有面零回归 | NFR4 | 全量绿 | 354 条 0 失败 | xcresult | build-and-test | Met |
| TVM-5 NFR5 降级姿态 | NFR5 | degraded/引导态 | 引导态在位 | 代码审查 | build-and-test | Met |
| TVM-6 FR4 分类浏览契约 | FR4.1-4.3 | 过滤/tags 用例过 | RemoteReadBrowseFaceTests 8 绿 | xcresult | build-and-test | Met（UI 眼验） |
| TVM-7 FR5 UI 五件 | FR5.1-5.5 | 编译落位 | 编译过、全部落位 | 编译记录 | build-and-test | Met（编译级）/眼验 |
| TVM-8 FR6 门 B 落地 | FR6.1 | 门 B 进流水线并绿 | 首跑 34/34 | 流水线日志 | build-and-test | Met |
| TVM-9 FR6.2 CGNAT 强制 | FR6.2 | 段内过/段外拒 | ConnectionPayloadTest 4 例绿 | 门 B | build-and-test | Met |
| TVM-10 CI 义务 | Testing Contract | — | — | — | — | N/A（计划无 CI Pipeline） |

## Loop-Back Log

（无——所有失败趟均为环境残留/fixture 就地修复，未触发代码回修。）
