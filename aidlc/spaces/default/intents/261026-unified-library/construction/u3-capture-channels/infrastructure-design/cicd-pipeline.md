# 交付流水线设计 — u3-capture-channels

> 输入：[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。本单元无新增基础设施面——**沿用 U1 已批准的本地交付流水线**（u1 cicd-pipeline.md：Bolt 六步、四门必过、80% 目标门槛，适用每个 Bolt，无 CI、无云设施）；本文件只落 U3 特有内容。

## U3 的质量门执行（与四门对齐）

| 门 | 执行面 | U3 特有内容 |
|---|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator`（本地） | 新增套件随跑：ImageStoreTests（原子写/缩略图回落/读取面/白名单）、ChannelDirectoryTests（0600/读回/删除/轮换）、CaptureServerTests（回环真实起停，响应面 200/401/400/413/500/5s 两可断言 + **T7④ 端口接缝×重试上限→degraded、进程内 C2 直调照常**）、MultipartParserTests（状态机/未知部件/超限）、ShareSubmissionTests（注入接缝五路失败态 + **T7⑥ 映射纯函数**） |
| B 覆盖率 ≥80% 目标 | xccov 报告，全量套件绿为前提 | u3 新文件计入单元口径；全 target 口径悬而未决沿用现状（build-and-test 阶段人判定稿，非本单元阻塞项） |
| C SwiftFormat --lint | 全仓 | 覆盖 `Curator/CaptureChannels/` 与 ShareExtension 源码（`ShareExtension/`），不豁免 |
| D SwiftLint 0 error | 全仓 | 同上；扩展 target 同规则集（.swiftlint.yml 单套配置） |

## U3 特有构建面

- **ShareExtension target**：XcodeGen `project.yml` 增补 app-extension target（type: app-extension，NSExtension 分享目标点），挂进 Curator scheme 的 Build 阶段——四门在构建主 scheme 时即同时编译两 target（编译失败=门失败）。**严禁直接编辑 pbxproj**（ALWAYS 规则）。
- **entitlements 前提（T5）**：主应用与 ShareExtension 两 target 各自 entitlements 声明同一 App Group id；本文件把「entitlements 文件由 code-gen 生成并列入其验证步」定为流水线前置检查——缺失即 A 门前的构建失败。
- **回环端口/真实监听**：CaptureServerTests 起停真实 NWListener（随机端口）；测试环境防火墙提示不出现（回环监听无需用户授权），无需特殊 CI 配置（本地流水线本就无人值守）。

## 无部署面

发布=本地构建+打包脚本（team.md Deployment：archive → codesign → DMG），属既有记录非本单元新增；ShareExtension 随 .app bundle 打包，无独立交付物。无 CI（访谈 Q4=A 替换为本地执行，affirmed deviation）。

## 风险与回归锚点

- **零出网符号审计**：u3 主应用侧模块零 URLSession 出网符号（NFR7.7）——code 期源码扫描断言（脚本随 A 门执行）。
- **扩展源码进格式/静态检查**：新增目录纳入两工具扫描范围（C/D 门），防止双 target 风格漂移。
- **entitlements 漂移**：project.yml 为唯一事实来源；重生成后 diff entitlements 哈希入 Bolt 六步的自检项。
