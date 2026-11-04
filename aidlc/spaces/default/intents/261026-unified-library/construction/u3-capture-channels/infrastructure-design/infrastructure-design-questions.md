# 基础设施设计问题 — u3-capture-channels

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

> 背景：U3 kind=library（cicd-pipeline/traceability 两件）。无新增基础设施面——沿用 U1 已批准的本地交付流水线（四门必过、无 CI），本单元只落 U3 特有内容（ShareExtension target 构建面）；本阶段无问题。

（本阶段无问题。）

## Consolidated Summary Confirmation

- **沿用 U1 本地交付流水线**：Bolt 六步、四门必过（全量测试/覆盖率 80% 目标/SwiftFormat --lint/SwiftLint 0 error）、无 CI、squash 合入 main——U3 不新增任何基础设施。
- **U3 特有构建面**：ShareExtension target（XcodeGen project.yml 增补）与主 target 同 scheme 构建验证；两 target entitlements 声明同一 App Group id（T5 前提）；SwiftFormat/SwiftLint 覆盖扩展源码不豁免。
- **测试进 A 门**：u3 新套件（ImageStore/ChannelDirectory/CaptureServer 回环/MultipartParser/ShareSubmission 注入）随全量测试跑；覆盖率口径沿用现状（build-and-test 阶段定稿）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
