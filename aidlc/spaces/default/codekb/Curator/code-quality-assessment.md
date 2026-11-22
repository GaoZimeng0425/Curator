# Code Quality Assessment — Curator

## 测试覆盖
- **规模**：CuratorTests 38 文件 / 319 个 `func test`（宿主 = 主应用 TEST_HOST）；CuratorUITests 2 文件 / 6 用例（GalleryAccessibilityAudit + ZZProbe）；extractor vitest 9 个 `it`（jsdom + 静态 fixture，真实 Readability 提取、零网络）。
- **覆盖面**：契约测试为主的口径——CaptureServer（16，含 401 同构/413 定序/degraded 注入）、MultipartParser、ChannelDirectory、ShareSubmission（15，接缝注入桩）、WikiMCPServer/Tools/Forwarder（23）、FrontmatterCodec（19）、FileStore/WikiLibrary 写路径、MetadataFetcher 双分支（fixture 直测纯函数，不真出网）、BilibiliVideoLink/InlinePlayer/VideoPresentation、ArticleExtractor/FrontmostSource/OriginalPage（新文件均有配套）、MigrationRunner（21）。
- **纪律**：测试执行收口 build.sh 门 A（用户口径：不单独主动跑测试；e2e/XCUI 只有用户点名才跑）；存量测试保持绿是硬约束（NEVER 删/跳/放宽断言）。
- **Coverage 配置**：Swift 侧门 A 带 `-enableCodeCoverage YES`（无阈值门）；extractor `coverage.thresholds.lines: 80`（include content/）。

## Lint / 格式化
- SwiftFormat（门 C `--lint .`，排除 .dd/aidlc/.git/xcodeproj）+ SwiftLint（门 D，included 白名单三目录；存量校准：trailing_comma 关、identifier_name min 1、force_try warning、line_length 160/280、type_body_length error 400——样式规则迁就存量，不为 lint 重写代码）。
- extractor 侧 prettier（门 C 在 extractor/ 内 `--check .`，.prettierignore 排除产物/依赖）。
- 修复模式优先：`swiftformat Curator CuratorTests ShareExtension` / `npx prettier --write`（AGENTS.md 在案）。

## 构建门 / 发布
- 无远端 CI；`build.sh` 内联双栈五门（C/D/A/A′/A″）默认必跑，`--skip-gates` 仅限冒烟调试；门后 archive→真签名→DMG(keep-last)→/Applications→冒烟（60s 看门狗 + autoquit）→重启正式实例（保护 --mcp 转发进程不被误杀）。
- project.yml 是唯一构建事实来源（NEVER 直接编辑 pbxproj）；动结构先 `xcodegen generate` 再 build.sh。
- 每轮改动后自动执行 `./build.sh` 修到绿（AGENTS.md 用户指令）。

## 文档质量
- 源码中文注释密度极高且带依据编号（FR/BR/AC/NFR/ADR/契约 C1-C4/W1-W5 引用遍布），「为什么这么写」的决策注释成体系——逆向可追溯性强。
- 根文档：DESIGN.md（v6 设计规范，头部标注被 requirements v7 吸收）、AGENT-FLOW-SKELETON.md（开发流程骨架）；设计过程集中在 `design/` 六个日期目录。无 README（项目规则：NEVER 写三本手册的 md——应用侧只读事实源）。
- MCP 自文档：about 工具返回整理手册，工具 description 内嵌整理约定（协议级冗余）。

## 技术债
1. **旧代 SwiftData 核心整套并存**（ItemStore/UserStateStore/LibraryStore/AppModel/Models/Project*/DailyReportParser/Migration/WikiExporter）：仅服务一次性迁移与导出，正常运行不触碰但仍编进主 target、占 lint/类型面。
2. **工作区未提交的大改**（extension/ 删除、extractor 化、pairing 文件删除）：`project.yml`/`build.sh` 已切换，但 20+ 文件处于修改态——需一轮 build.sh 全绿收口后提交（扫描时点尚未收口）。
3. **生成产物提交进仓**：`Curator/Resources/extractor-bundle.js`（注释明示「改 extractor.ts 后手动重跑脚本同步」，有忘同步风险）与 `Curator.xcodeproj`（XcodeGen 生成物）。
4. **lint 存量迁就配置**：type_body_length 400 / force_try warning 等为既有大文件保留（有意决策，非腐化信号，但抬高了新增大类型的容忍度）。
5. **硬编码路径**：`LibraryStore.defaultRootPath = ~/Documents/Learn/macos`（旧代三手册遗留，仅迁移路径可达）。
6. **MCP 读面无分页**：list_inbox 截 200、search 上限 100——对移动端大批量只读消费不友好（当前 intent 相关）。

## 质量快评（3 点量表，code-analysis-guide 口径）
- 命名清晰：good（中文注释 + 依据编号 + 语义化命名）
- 函数尺寸：good-fair（编排方法有拆分纪律；大视图类型靠 lint 阈值迁就）
- 错误处理：good（降级不吞错、Pulse 留痕、错误前缀供 agent 自愈）
- 测试在场：good（契约面全覆盖；UI 实现层薄）
- 重复：good（共源/单一事实源纪律严：ChannelConstants/FrontmatterCodec/WikiID 均唯一授权点）
- 死代码：fair（旧代 SwiftData 域与 Gallery 残留组件按计划保留）
