# Code Summary — u2-capture-core

> 生成执行：aidlc-developer-agent，15/15 计划步骤完成（TDD 红绿重构）；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` → TEST SUCCEEDED，**78/78 用例绿**（既有 51 零删除/零跳过/零放宽 + 新增 27）。

## 文件创建/修改

**新建（应用源码 5 + 测试 4）**：`Curator/Capture/CaptureTypeInference.swift`（BR2.1 纯函数+视频域名清单）、`MetadataFetcher.swift`（会话工厂：2s/4s 两层超时、GET-only、8MB/1MB 字节封顶、og:meta 字符串提取、`<title>` 兜底、favicon 独立降级、手动逐跳重定向 ≤5）、`CapturePayload.swift`（C2 全形状：CaptureSource/Payload/Outcome/Submitting/CaptureError）、`CaptureService.swift`（W1 编排+W2 补抓，@Observable，注入 C1 端口/fetcher/记录器/C3 挂点协议）；`CuratorTests/`：CaptureTypeInferenceTests(6)/MetadataFetcherTests(8)/CapturePortTests(3)/CaptureServiceTests(10)。

**修改**：`Curator/Ports/LibraryCorePort.swift`（移除 U1 预留 C2 形状段，留指针注释——契约所有权归 u2）；`CuratorTests/LibraryCorePortTests.swift`（接缝测试升级，见契约升级）；`Curator.xcodeproj/`（xcodegen 再生成）；计划文件逐格打勾。

## 契约升级（已批准计划 Step 9-10）

1. `CaptureOutcome` → `enum { case created(LibraryItem, degradedMetadata: Bool); case existing(LibraryItem) }`（**degradedMetadata = 契约 C2 冻结名**，nfr-design R-02 吸收完成）；带标签 pattern 匹配钉死标签名。
2. `CaptureSubmitting.submit` 升为 `async throws`（错误上抛能力）。
3. `LibraryCorePortTests` 接缝断言升级为「CaptureService 实现 CaptureSubmitting + ItemStore 仍不实现」——断言增强非削弱。

## 关键实现决策

1. **W2 补抓走 `update()` 而非 `upsert()`**：U1 upsert 命中只并 tags 不覆盖内容（BR1.1 防重放冲掉编辑）；标题/站点补全必须走 BR1.4 显式 update——机制不同但正是规则引用的语义。
2. **重定向手动逐跳跟随**（≤5 跳防环）：URLProtocol stub 场景系统不自动跟随（独立 swift 探针证实）；每跳各有 2s/4s 预算，生产单 task 自动路径不受影响。
3. **超时口径**（nfr-design R-01 吸收）：注释与断言统一为「单 GET 硬上界 4s，fetch 步骤最坏 ≈8s」。
4. `payload.note` 挂 `UserMark.note`（C1 条目 schema 无 note 字）；favicon 扩展名固定 png；imageData 空标题回落「图片」按 BR1.2 合成 key 判重（U3 通道需带文件名——已知边界，u3 落地时注意）。

## 测试覆盖摘要

- 新增 27 用例 / 4 套件全绿；全量 78/78（既有 51 保绿）。
- 覆盖率（xccov 双口径）：**U2 新增 Swift 文件 92.68%**（342/369；Inference 100 / Payload 100 / Fetcher 94.82 / Service 88.74）≥80%；**全 target 44.47%**（2302/5177，v0.1 存量 UI 零覆盖拉低，非本单元引入）。硬门槛适用口径按 cicd 留开项 build-and-test 人门定夺。

## 未执行测试

无——所有新测试均随全量命令执行且绿。

## 计划偏差

C2 形状整体迁出 u1 端口文件（计划字面为「调整」，实迁入 `Capture/CapturePayload.swift`，u1 留指针注释）；编排用例 10 个（计划枚举了 10 项行为，全覆盖）；其余照计划。
