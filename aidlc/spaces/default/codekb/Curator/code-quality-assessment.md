# Code Quality Assessment — Curator

## 测试覆盖
- **规模**：CuratorTests 38 文件 / 335 个 `func test`（宿主 = 主应用 TEST_HOST）；CuratorUITests 2 文件 / 6 用例（GalleryAccessibilityAudit + ZZProbe）；extractor vitest 9 个 `it`（jsdom + 静态 fixture，真实 Readability 提取、零网络）；android 单测 4 类 / 21 用例（JUnit4 + MockWebServer 桩网络面，不 mock Retrofit 接口本身）。
- **覆盖面**：契约测试为主的口径——CaptureServer（含 401 同构/413 定序/degraded 注入）、MultipartParser、ChannelDirectory、ShareSubmission（接缝注入桩）、WikiMCPServer/Tools/Forwarder、FrontmatterCodec、FileStore/WikiLibrary 写路径、MetadataFetcher 双分支（fixture 直测纯函数，不真出网）、BilibiliVideoLink/InlinePlayer/VideoPresentation、ArticleExtractor/FrontmostSource/OriginalPage（配套齐全）、MigrationRunner；**远程只读面 RemoteReadTests 16 条**（token 生成/吊销/0600、路由钳制与穿越拒绝、tailnet 段判定、401 字节级同构、refresh 端到端吊销、tree/items 分页/目录过滤/detail/search 权重/images 字节——回环随机端口真收发，hostProvider 注入保持封闭）；**android 4 类 21 条**：ConnectionPayloadTest 6（QR 载荷容错：坏 JSON/缺字段/版本不认识/字段非法全 null）、DtoTest 5（fixture 解析契约防漂移）、PaginationTest 4（游标边界）、RepositoryTest 6（MockWebServer happy path/401→Unauthorized/404→NotFound/500→Server/连接拒绝→Unreachable）。
- **纪律**：测试执行收口 build.sh 门 A（用户口径：不单独主动跑测试；e2e/XCUI 只有用户点名才跑；android 走单独 gradle 门）；存量测试保持绿是硬约束（NEVER 删/跳/放宽断言）。
- **Coverage 配置**：Swift 侧门 A 带 `-enableCodeCoverage YES`（无阈值门）；extractor `coverage.thresholds.lines: 80`（include content/）；Android 无覆盖率门。

## Lint / 格式化
- SwiftFormat（门 C `--lint .`，排除 .dd/aidlc/.git/xcodeproj）+ SwiftLint（门 D，included 白名单三目录 Curator/CuratorTests/ShareExtension；存量校准：trailing_comma 关、identifier_name min 1、force_try warning、line_length 160/280、type_body_length error 400——样式规则迁就存量，不为 lint 重写代码）。**android/（Kotlin）与 extractor/（TS）不在 Swift lint 面**：Kotlin 侧无 ktlint/detekt 配置，格式靠 Kotlin 官方 code style（gradle.properties `kotlin.code.style=official`）。
- extractor 侧 prettier（门 C 在 extractor/ 内 `--check .`，.prettierignore 排除产物/依赖）。
- 修复模式优先：`swiftformat Curator CuratorTests ShareExtension` / `npx prettier --write`（AGENTS.md 在案）。

## 构建门 / 发布
- 无远端 CI；`build.sh` 内联双栈五门（C/D/A/A′/A″）默认必跑，`--skip-gates` 仅限冒烟调试；门后 archive→真签名→DMG(keep-last)→/Applications→冒烟（60s 看门狗 + autoquit）→重启正式实例（保护 --mcp 转发进程不被误杀）。
- project.yml 是唯一构建事实来源（NEVER 直接编辑 pbxproj）；动结构先 `xcodegen generate` 再 build.sh。
- **android/ 是流水线盲区**：gradle 构建/单测不进 build.sh，验证口径为独立 gradle 门（`./gradlew testDebugUnitTest` / `assembleDebug`），发布时不随流水线验证 Android 面。
- 每轮改动后自动执行 `./build.sh` 修到绿（AGENTS.md 用户指令）。

## 文档质量
- 源码中文注释密度极高且带依据编号（FR/BR/AC/NFR/ADR/契约 C1-C4 引用遍布），「为什么这么写」的决策注释成体系——逆向可追溯性强。新增的 RemoteRead/android 代码延续同一纪律（每个文件头注释引 FR 编号，JavaDoc/KDoc 风格统一）。
- 根文档：README.md（v0.2.0 新增：Android Reader 双端使用说明 + debug APK 构建步骤）、DESIGN.md（v6 设计规范）、AGENT-FLOW-SKELETON.md（开发流程骨架）；设计过程集中在 `design/` 六个日期目录。
- MCP 自文档：about 工具返回整理手册，工具 description 内嵌整理约定（协议级冗余）。

## 技术债
1. **旧代 SwiftData 核心整套并存**（ItemStore/UserStateStore/LibraryStore/AppModel/Models/Project*/DailyReportParser/Migration/WikiExporter）：仅服务一次性迁移与导出，正常运行不触碰但仍编进主 target、占 lint/类型面。
2. **android/ 未进 build.sh 流水线**：gradle 门独立执行，发布流水线不验证 Android 面；无 ktlint/detekt 静态检查。
3. **生成产物提交进仓**：`Curator/Resources/extractor-bundle.js`（注释明示「改 extractor.ts 后手动重跑脚本同步」，有忘同步风险）与 `Curator.xcodeproj`（XcodeGen 生成物）、android gradle-wrapper.jar（标准 wrapper，惯例可接受）。
4. **lint 存量迁就配置**：type_body_length 400 / force_try warning 等为既有大文件保留（有意决策，非腐化信号，但抬高了新增大类型的容忍度）。
5. **硬编码路径**：`LibraryStore.defaultRootPath = ~/Documents/Learn/macos`（旧代三手册遗留，仅迁移路径可达）。
6. **MCP 读面无分页**：list_inbox 截 200、search 上限 100——Android Reader 已绕开（/api/v1/ 分页 50/200），MCP 侧未改。
7. **compose-richtext 用 alpha 版**（1.0.0-alpha02）：markdown 渲染依赖尚非稳定版。

## 质量快评（3 点量表，code-analysis-guide 口径）
- 命名清晰：good（中文注释 + 依据编号 + 语义化命名；Kotlin 侧同风格 KDoc）
- 函数尺寸：good-fair（编排方法有拆分纪律；大视图类型靠 lint 阈值迁就）
- 错误处理：good（降级不吞错、Pulse 留痕、错误前缀供 agent 自愈；android 端 LibraryError 四类可操作文案）
- 测试在场：good（Swift/TS/Kotlin 三栈契约面全覆盖；UI 实现层薄）
- 重复：good（共源/单一事实源纪律严：ChannelConstants/RemoteReadModels/Dto.kt 各为其面的唯一授权点；RemoteReadEngine 与 CaptureServerEngine 的同构是有意的模式复刻而非复制漂移）
- 死代码：fair（旧代 SwiftData 域与 Gallery 残留组件按计划保留）
