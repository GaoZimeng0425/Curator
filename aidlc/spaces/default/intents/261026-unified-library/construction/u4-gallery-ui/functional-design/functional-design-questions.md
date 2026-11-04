# 功能设计问题 — u4-gallery-ui

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [退役] 收件箱移除与既有收件箱测试的处置（ADR-005）？

背景：ADR-005 已定收件箱移除。但 project.md NEVER 规则保护「收件箱邮件契约」语义测试（testViewMarksTriaged / testInboxVisitListKeepsReadItems / testMarkUnread）；v5 的通用状态/收藏/笔记（US2.4）**沿用** UserStateStore 语义——已阅/收藏/笔记本身不退役。

A. 按语义拆分退役——收件箱**浏览快照**语义测试（进入时快照、已读行不消失）随收件箱视图退役删除（ADR-005 为裁决依据，退役清单记录每条删除理由）；**状态标记**语义测试（已阅/未读/收藏/笔记写入）保留并扩展到五类（US2.4 语义沿用）
B. 全部保留——收件箱视图删了但 20 个既有测试全部原样保留（快照语义无对应功能，测试空转）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [排期] 设计图分区在 U5 就绪前的形态？

背景：AC2.1.2 设计图分区为瀑布流（U5 挂 U4 分区）。U4 先交付时 U5 未落地。

A. 网格占位——U4 期设计图分区先用与其他类一致的卡片网格（图缩略），U5 落地后替换为瀑布流（挂点按 U5 协议预留）
B. 空分区——U4 期设计图分区仅空态+CTA，瀑布流完全随 U5 出现
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **收件箱测试按语义拆分退役**：浏览快照语义测试随收件箱视图退役删除（ADR-005 裁决依据，退役清单逐条记录理由）；状态标记语义（已阅/未读/收藏/笔记写入）保留并扩展到五类（US2.4 沿用）。
- **设计图分区网格占位**：U4 期先用与其他类一致的卡片网格（图缩略），U5 落地后替换瀑布流（挂点协议预留）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
