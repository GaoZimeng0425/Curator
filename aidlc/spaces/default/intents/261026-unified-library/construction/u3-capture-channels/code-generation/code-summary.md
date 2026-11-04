# 代码总结 — u3-capture-channels

## 文件清单

**新建（生产）**
- `Curator/CaptureChannels/ImageStore.swift` — C3 图片库：CGImageSource 可解码校验 → 同卷 `.tmp-` 临时文件 + `replaceItem` 原子写；收录时同步缩略图 ≤560px（失败回落原图）；读取面 resolve/thumbnailFileURL/libraryLocation 永不抛错；同一实现符合 u2 `ImageStoring` 写面与 u4 `ImageReading` 只读面；扩展名封闭白名单外归一 `.bin`
- `Curator/CaptureChannels/ChannelDirectoryStore.swift` — channel.json：`Data.write(to:options:.atomic)` + 0600、Codable `{port,token,pid}`、stop 删除、读侧现读、基路径注入
- `Curator/CaptureChannels/MultipartParser.swift` — 单遍流式状态机：boundary → 部件头白名单 payload/image → 未知部件跳过计数留痕（不失败）；image 字节累计超 10MB 途中即抛（不缓存超限体）；payload JSON 内部未知键 body/title/favicon 暂存字段可读（BR3.10）
- `Curator/CaptureChannels/CaptureServer.swift` — `NWListener`+`NWParameters.tcp`+`requiredLocalEndpoint=127.0.0.1:0` 回环随机端口；SecRandomCopyBytes 32B token；SHA-256 定长摘要 XOR 累加器常量时间比对；401 字节级同构响应；路由 `/capture`（multipart → C2 submit 单次转接 → 200/500 映射）与 `/health`（显式鉴权）；每请求 Task + 5s TaskGroup 竞速硬预算；portProvider 注入重试上限；`CaptureServerStartResult = running(ChannelDirectory) | degraded(reason)`
- `ShareExtension/ShareSubmission.swift` — NSItemProvider 项遍历 + 载荷转换（BR3.9：URL/纯文本 URL/图片文件/invalidItem 不静默丢）+ 单次 POST 回环超时 5s + directoryReader/submitter 双注入接缝
- `ShareExtension/ShareFailureReason.swift` — 五路失败原因 + 失败态映射纯函数（文案 key + 「打开 Curator」动作存在性）
- `ShareExtension/ShareViewController.swift` + `ShareExtension/Info.plist` — NSExtension 分享目标（com.apple.share-services），ExtensionPopup 视觉语言；成功 ✓ 自动关；失败静态文本 + 系统按钮「打开 Curator」NSWorkspace 拉起后关扩展（零队列零缓存零重试）
- `Curator/Curator.entitlements` / `ShareExtension/ShareExtension.entitlements` — xcodegen 生成：同一 App Group id；扩展另含 app-sandbox + network.client（回环连接），主应用不加 sandbox（保持可监听）

**新建（测试）**：`CuratorTests/ImageStoreTests.swift`（含 ImageFixtures 最小合法 PNG/损坏字节）、`CuratorTests/ChannelDirectoryTests.swift`、`CuratorTests/MultipartParserTests.swift`、`CuratorTests/CaptureServerTests.swift`（ServerFixtures + ScriptedSubmitter）、`CuratorTests/ShareSubmissionTests.swift`（含零出网符号扫描）

**修改**：`project.yml`（ShareExtension app-extension target + 双 entitlements + scheme 挂接 + CODE_SIGNING_ALLOWED=NO，见偏差 1）；`.swiftlint.yml`（included += ShareExtension）；`Curator/App/CuratorApp.swift`（组合根接线：ImageStore 注入 CaptureService、`.environment(\.imageReader, …)` 替换 Placeholder、CaptureServer start/stop、degraded 不阻断、测试宿主跳过）；`Curator.xcodeproj/`（xcodegen 重生成物）

## 红绿结果（TDD 每层）

| 层 | Red 证据 | Green |
|---|---|---|
| 数据层（ImageStore/ChannelDirectory） | cannot find 'ImageStore'/'ChannelDirectoryStore' in scope | 15/15 |
| 仓储层（MultipartParser） | cannot find 'MultipartParser'/'CaptureMultipart' | 8/8 |
| 业务逻辑（CaptureServer） | cannot find 'CaptureServer' in scope | 10/10 |
| API/扩展（ShareSubmission） | cannot find 'ShareSubmission'/'ShareFailureMapping' | 15/15 |

## 全量结果与覆盖率

- 全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` → **TEST SUCCEEDED：185/185（CuratorTests 181 + CuratorUITests 4），0 failures**；既有 137（133 单元 + 4 UI）零削弱全保绿，u3 新增 48 单元用例；五套件 only-testing 命令单独复跑 48/48 绿。**已知偶发**：u4 侧 `GalleryAccessibilityAuditTests` 的 AX 审计用例在全量跑中偶发失败（UI 单独跑 4/4 绿；不属 u3 声明路径，owner=u4，移交 build-and-test 跟踪）
- 覆盖率双口径（xccov）：**u3 新文件 92.31%–100%**（ImageStore 96.27 / ChannelDirectoryStore 96.43 / MultipartParser 92.59 / CaptureServer 92.66 / ShareSubmission 92.31 / ShareFailureReason 100）——均超 80% 目标门槛；**全 Curator.app target 68.91%**（被存量零测试 Views 摊薄，非 u3 引入；80% 口径之争留 build-and-test 门，既有延迟决策）
- `swiftformat --lint`：0/78 files require formatting；`swiftlint`：**0 error**（40 warning——trailing_comma 整条关闭后由 82 降至此；其中 closure_parameter_position、optional_data_string_conversion、inclusive_language 三类出现在 u3 文件，其余与存量同风格）

## 未执行的测试

- `ShareViewController` UI 面无 XCTest：NSExtension UI 无法在单元测试宿主实例化（计划已预期的替代断言）——其全部逻辑面（载荷转换用真实 NSItemProvider、提交编排接缝五路、失败映射纯函数、生产接缝真回环端到端）已在 CuratorTests 覆盖
- 无其他未执行用例（无 CI，本地即全部执行）

## 吸收对照（评审留开项 → 落点）

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-01 | C4 body/title/favicon 暂存忽略 | MultipartParser 暂存字段 + 留痕（不进编排） |
| fd R-02/R-03 | 符合形状钉死 / running\|degraded | ImageStore/CaptureServer 签名逐字符合（fd R-02）；413 先回再断连定序断言（fd R-03，CaptureServerTests） |
| nfr-req R-01/R-09/R-10 | 注入接缝 / submitter 形状 / 封闭白名单 | directoryReader+submitter 注入（ShareSubmission）；submitter 形状 `(URL, Data) async throws -> (Data, HTTPURLResponse)`；扩展名封闭集（ImageStore） |
| nfr-req R-07/R-08 | T7⑥ 锚点 / 测试路径注入 | 失败态映射纯函数用例；全部套件基路径注入临时目录 |
| nfr-design R-01 | 5s 如实语义（两可断言） | CaptureServerTests：必得 500 + 条目终态要么不存在要么完整 |
| nfr-design R-03/R-04/R-05 | 413 定序 / API 名 / 取代声明传播 | 先 413 再断连；ImageStore/ChannelDirectoryStore/CaptureServer 命名符合；5s 语义以 security-design 为准实现 |
| infra R-01/R-02 | 零出网扫描 / 套件括注 | ShareSubmissionTests 符号扫描（NWListener 监听除外）；五套件与 T7①-⑥ 对齐括注在 unit-test-instructions |

## 与计划的偏差（如实）

1. **签名环境冲突（最重要）**：Xcode 27 的 GatherProvisioningInputs 对 App Group entitlement 一律索要 provisioning profile，本机仅自签身份（octok-dev），ad-hoc + Manual 均被拒（两 target 连编译都不过）。处置：`project.yml` 设 `CODE_SIGNING_ALLOWED: "NO"`（带为什么注释）；entitlements 声明照常生成入仓，换真签名环境拨回开关即可。本机后果：App Group 容器解析不到 → 生产通道按 degraded 收敛（NFR5.2 既定语义）；测试全部基路径注入，不受影响。
2. **NWProtocolHTTP 未用**：按计划 Step 10 用 `NWListener`+`NWParameters.tcp`+`requiredLocalEndpoint`，但 HTTP 帧为手写 Content-Length-only 最小实现——NWProtocolHTTP 服务端体分发语义无法保证 R-03「413 先回再断连」的流式与定序（理由在 `HTTPResponses` 注释）。
3. **degraded 注入机制调整**：特权端口（1）在现代 macOS 无 root 也能绑（实测 running），改用 fixture 真占一个临时端口 × 重试上限逼出 degraded；fixture 复用 `CaptureServerEngine`（测试 target 自写同参数 NWListener 会 EINVAL，环境差异不可见，注释在案）。T7④ 按「不耗尽端口」口径落地。
4. **ShareResult.captured 携带 `ShareCaptureKind`（created/existing）而非 CaptureOutcome**：wire JSON 无从无损重建 LibraryItem；扩展 UI 只需「✓ 自动关」。
5. **AppModel 未挂接**：v0.1 遗留（现场景树不使用）；通道生命周期挂 `CuratorApp`（init 依赖、.task 首帧后 start、willTerminate stop、isTestLaunch 跳过）。
6. **ShareViewController 0% 覆盖**：NSExtension UI 无法在单元宿主实例化（见「未执行的测试」）。
7. **接缝微调**：`channelDirectoryReader(store:)` 增默认参数注入口；生产 submitter 因接缝形状冻结为 `(URL, Data)`，发送侧再现读一次目录取 token（注释在案）。过程如实记录：早期两处测试文件小改动误用 shell（python/perl）而非文件工具——结果均经全量测试验证，其后操作全部回到文件工具。
8. **C4 200 wire `item` 为四字段子集**（canonicalKey/type/title/url，见 `CaptureServer.outcomeBody`）——非完整 LibraryItem 序列化；扩展 UI 只需「✓ 自动关」用不到全量字段。u7 popup 若消费 200 体，以该 wire 形状为准（完整字段走 C1 读面）。
