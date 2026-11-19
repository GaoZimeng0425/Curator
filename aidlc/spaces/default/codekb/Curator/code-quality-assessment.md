# Code Quality Assessment — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫）

## 测试覆盖形态

- **Swift 单测**（CuratorTests/，30 文件 / **251 个 test 函数**，XCTest，TEST_HOST=主应用）：按套件分布——MigrationRunner 21、WikiMCPServer 20、CuratorTests.swift（URLNormalizer/DailyReportParser/AppModel 等）19、CaptureServer 19、FrontmatterCodec 17、ShareSubmission 15、MetadataFetcher 15、FileStore 9、MarkdownHTML 9、ImageStore 9、MultipartParser 8、LibraryCoreStore 8、LogoStore 7、其余（Query 打分/时间分节/PreviewImageResolver/PreviewImageParser/ChannelDirectory/Pairing/Hotkey/URLFixup/QuickCapture/DesignDensity/MCPForwarder/LibraryCorePort/CapturePort/WritePath/WikiExport）2–6。
- **形态特征**：纯函数/协议注桩为主（MetadataFetching、Submitter、directoryReader、fetchImpl 等接缝密布）；临时目录注入替代真实容器（沿 u3 惯例）；fixture 驱动（Fixtures/ 5 个真实格式日报 md）；MCP 测试直接调 handleLine 断言 JSON-RPC 文本。
- **UI 测试**（CuratorUITests/，2 文件 6 用例）：可访问性 lite 走查（performAccessibilityAudit 在 macOS XCTest 缺失，降级为标签/命中区检查——偏差说明写在文件头）+ ZZProbe。
- **扩展测试**（extension/tests/，5 文件 **49 用例**，Vitest + jsdom）：captureClient 12、pairing 12、popupState 11、extractor 7、typeInference 7（含回环目的地 pinning 测试）。
- **覆盖率**：build.sh 门 A 开 `-enableCodeCoverage YES`（xcresult 留档）、vitest coverage-v8；无最低阈值门。
- **测试纪律（AGENTS.md 2026-11-12 用户指令）**：用户不明确说跑，就不跑任何测试（单测与 e2e/UI 皆然）——验证口径为 `xcodegen generate` + `xcodebuild build` 编译通过，UI 由用户眼验。背景：未签名 Debug 测试宿主触发「文稿」授权弹窗 + 历史环境红绿噪音。

## Lint / Format 配置

- **SwiftFormat**（.swiftformat）：swiftversion 6.0、indent 4、stripunusedargs closure-only、排除 .dd/aidlc/.git/Curator.xcodeproj。
- **SwiftLint**（.swiftlint.yml）：included 白名单三目录（含共源 ShareExtension，lint 不豁免）；`trailing_comma` 整条关闭（规则内联 disabled 写法无效，注释在案）；`force_try` 降 warning；`identifier_name` min_length 1（存量单字符闭包参数）；`line_length` 160/280。
- **extension**：eslint 9 flat config + prettier（.prettierrc/.prettierignore），`npx prettier --check .` 进门 C。
- 校准哲学（配置注释原文）：「样式规则迁就 v0.1 存量风格，不为 lint 重写既有代码；缩进与格式交给 SwiftFormat，避免两工具打架」。

## CI/CD

- **无远端 CI**。build.sh 本地双栈门（门 C swiftformat+prettier / 门 D swiftlint+eslint / 门 A xcodebuild test / 门 A′ wxt+tsc build / 门 A″ vitest+coverage）→ Release archive（无签名）→ codesign octok-dev（.appex→app）→ DMG keep-last 轮换 → /Applications recreate（跳过 `--mcp` 转发进程不误杀）→ 冒烟自检（dump-stats/autoquit 退出码 0）→ 重启正式实例。
- 版本取值：版本=最后 git tag（回退 0.1.0）、build=commit 数（environment-inventory V8 约束）。
- `--skip-gates` 旁路存在但注释限定「仅限冒烟/调试用，正式发布禁止」。

## 文档质量

- README 无（单人项目选择），但有：AGENTS.md（工作规则+测试纪律）、DESIGN.md（设计规范 v6 + 持续有效硬规则如「滚动条永远留位」）、AGENT-FLOW-SKELETON.md（五门开发流程）、design/ 全程设计档案（线稿/竞品/tokens/需求稿 v6→v7 迭代）。
- 代码内中文「为什么」注释密度极高且带依据编号（BR/NFR/ADR/fd/AC + 日期/用户裁决），关键并发与安全决策都有档案式注释——**可维护性最好的部分**。
- 文档漂移一处：WikiSceneView 头注释仍述「2s 轮询 + 窗口激活刷新拉齐」，与 2026-11-14「只读一次盘、不轮询不监听」的用户裁决及实现（全仓无 Timer）矛盾。

## 快评（3 点 scale）

| 维度 | 评级 | 说明 |
|---|---|---|
| 命名清晰 | good | 中文 title + 英文标识符自文档；枚举案例语义明确 |
| 函数尺寸 | good | 绝大多数 <30 行单职责；最长 WikiListView 814 行但是布局分段 |
| 错误处理 | good | throws 语义一致、留痕不吞错（Pulse）、错误前缀供 agent 自愈；mark 类按契约不抛错 |
| 测试在场 | good | 251+49 用例覆盖全部核心路径；无覆盖率阈值 |
| 重复 | fair | 目录安全化两份实现（WikiSlug.sanitizedDirectory vs WikiMCPTools.sanitizeProposedDir，注释已自知）；String.nonEmpty 私有扩展重复 3 处 |
| 死代码 | poor | 旧 SwiftData 层 ~3.2k 行 + AppModel.swift 142 行零引用（见下） |

## 技术债清单

1. **旧 SwiftData 架构遗留层在仓**（Stores/、Models/LibraryItem、Parsing/DailyReportParser、Ports/、Migration/ 共 ~3.2k 行）：现役消费点仅 `--curator-export-wiki` 一次性导出与 ShareExtension 共源类型。误导风险：新贡献者可能以为 ItemStore 是存储层——实际事实来源是 FileStore/文件树。
2. **AppModel.swift 死代码**（Curator/App/AppModel.swift，142 行 LibrarySection/LibraryQuery/AppModel）：全仓 grep 零引用。
3. **WikiSceneView 头注释漂移**（「2s 轮询」）：应更正为「只读一次盘，写路径全经应用内」。
4. **try! ×5**（ProjectEntry.swift:67 + DailyReportParser ×4）：NSRegularExpression 静态字面量，编译期可证合法；swiftlint force_try 已降 warning 的既知存量（.swiftlint.yml 注释在案）。
5. **swiftlint:disable:next ×3**（optional_data_string_conversion）：lossy UTF-8 解码的既知用法（MetadataFetcher 1 + PreviewImageResolver 2）。
6. **签名环境债**：CODE_SIGNING_ALLOWED=NO 绕过 Xcode 27 App Group profile 门 + build.sh 手签补回——换正式开发者账号需回拨开关（注释在案，可控）。
7. **目录安全化双实现**与 **String.nonEmpty 三处私有重复**：小面额，收敛即可。
8. **手写 HTTP/1.1 帧**（Content-Length-only、无 chunked/keep-alive）：当前契约足够；扩展面若需流式需评估。

## 改进机会（优先级）

1. 退役旧 SwiftData 层与 AppModel（保留 WikiExporter 所需最小面或整体移入一次性工具 target）——最大净删量。
2. 更正 WikiSceneView 头注释；顺手把「轮询」语义从所有注释清掉。
3. 目录安全化合并到 WikiSlug 单一实现（MCP 侧调用它）。
