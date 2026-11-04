<!-- INVARIANT: examples are single-line HTML comments so a fresh template parses to total=0 (MEMORY_EMPTY). Do NOT un-comment or split across lines. t100 guards this. -->
> This file is kept up to date automatically while the stage runs. Add observations at the review step, not by editing here directly.

## Interpretations
<!-- example: 2026-05-29T10:14:32Z — chose REST over GraphQL; the consuming team only needs CRUD, revisit if subscriptions land -->
- 2026-10-30T06:41:33Z — [unit u3-capture-channels] 计划复选框在评审请求时会被引擎归一化复位（tick 后到 reviewer 读文件之间丢失，评审轮 1 抓到 15/15 未勾）；按「工作已完成、重新勾上」处置。后续单元：评审请求前重验勾选状态。
## Deviations
<!-- example: 2026-05-29T10:14:32Z — skipped the optional caching layer the stage prose suggested; the dataset is small enough that it adds risk -->
- 2026-10-31T09:19:31Z — [unit u7-browser-extension] 会话中断后由监督会话接手续作：盘上计划 Step 1-13 已勾（产物核实于 workspace），Step 14 extension 半边（popup/options/background）已有产出未勾，Swift 半边（SettingsView 配对区+组合根接线）未动；brief 未携带中断进度节，以盘上勾选+文件现状为断点依据，Step 14 先核验再补齐。
- 2026-10-30T06:41:33Z — [unit u3-capture-channels] Xcode 27 GatherProvisioningInputs 对 App Group entitlement 一律索要 provisioning profile，自签身份无法过编——project.yml 设 CODE_SIGNING_ALLOWED=NO（带注释），entitlements 声明照常入仓，换真签名环境拨回；本机生产通道按 degraded 收敛（NFR5.2 既定语义），测试全走基路径注入不受影响。
## Tradeoffs
<!-- example: 2026-05-29T10:14:32Z — picked TDD over BDD this run; the team is unit-first and the domain is well-understood -->
- 2026-10-30T06:41:33Z — [unit u3-capture-channels] HTTP 服务端帧手写 Content-Length-only 最小实现而非 NWProtocolHTTP——后者服务端体分发语义无法保证「413 先回再断连」的流式与定序（fd R-03 定序断言）；NWListener 传输层照计划用 Network.framework。
- 2026-10-30T06:41:33Z — [unit u3-capture-channels] C4 200 wire item 回四字段子集（canonicalKey/type/title/url）而非完整 LibraryItem——wire JSON 无从无损重建 SwiftData 对象；u7 消费以 wire 形状为准，已在 code-summary 偏差清单申报。
## Open questions
<!-- example: 2026-05-29T10:14:32Z — confirm the retention window with compliance before the next stage hardens the schema -->
- 2026-10-30T06:41:33Z — [unit u3-capture-channels] u4 侧 GalleryAccessibilityAuditTests 全量跑偶发 AX 失败（单跑绿，owner=u4）；build-and-test 需跟踪并定偶发口径。
