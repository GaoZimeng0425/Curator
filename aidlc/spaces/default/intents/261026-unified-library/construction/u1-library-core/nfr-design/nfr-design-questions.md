# NFR 设计问题 — u1-library-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [安全] 本地库数据保护基线？

背景：NFR7.1 零网络、无合规约束、单人使用。SwiftData 库文件落在应用支持目录。security-design.md 需要定加密/存储保护基线。

A. 依赖系统层——FileVault 全盘加密 + macOS 应用沙盒容器隔离，应用层不再加密（零新增复杂度，与现有 Curator 一致）
B. 应用层加密——对敏感字段（note/body）做应用层加密后再入库（密钥管理进 Keychain，复杂度与调试成本显著上升）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [可观测] 数据层错误日志基线？

背景：无 CI、单机应用；Construction 护栏要求集成边界错误必须暴露或记录。ItemStore/UserStateStore 的容器写入失败路径需要日志策略。

A. os.Logger 统一日志——subsystem 按应用、category 按 store/query 分类，Console.app 可查，零依赖
B. 暂不加日志——错误全部 throws 上抛由调用方处理，仅测试断言覆盖
C. 尚未明确
X. Other (please specify)

[Answer]: X（原答「使用好用的库，不想用 Console.app，要可留痕、出了问题不自己翻日志」）→ 追问后定为 A. Pulse——SPM 引入，日志留痕（本地库），app 内置 PulseUI 查看器直接翻日志，无需 Console.app

## Q2 追问. 日志库具体选型？

A. Pulse（推荐）——日志+网络全留痕，内置查看器界面，app 里直接翻日志
B. SwiftyBeaver——轻量文件日志，但查问题仍要打开日志文件
C. swift-log + 文件后端——Apple 官方 API，查看体验自己搭
D. 自研轻量日志页——不引第三方，Debug 菜单内置简易日志页

[Answer]: A

## Consolidated Summary Confirmation

- 数据保护基线：**依赖系统层**——FileVault 全盘加密 + macOS 应用沙盒容器隔离，应用层不再加密（与现有 Curator 一致，零新增复杂度）。
- 错误日志基线：**引入 Pulse 日志库**（SPM，本项目第二个第三方依赖）——数据层错误统一走 PulseLogger 留痕到本地日志库，app 内置 PulseUI 查看器直接翻日志，不依赖 Console.app；此决策更新 nfr-requirements 技术栈决策 T6 的「零新增依赖」表述。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
