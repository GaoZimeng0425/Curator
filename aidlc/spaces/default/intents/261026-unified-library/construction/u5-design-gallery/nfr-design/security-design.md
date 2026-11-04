# 安全设计 — u5-design-gallery

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。u5 零网络/零新写路径/零凭据（nfr-requirements 已裁定）；本文件给 NFR4.7 批量写编排与 NFR6.3 可访问性的技术设计。

## 边界沿用（零新面声明）

- 取数只经 C1（snapshot/find）、写只经既有 C1 `upsert`（逐项；命中既有条目走 appendTags 标签并集——与批量打标签语义等价，BR1.4 的 `update` 留给内容显式更新不在此用）、图片只读经 C3 三方法；无 URLSession、无路径拼接（沿 u4 呈现安全口径）。
- 图片渲染走系统解码器（CGImageSource），不执行嵌入脚本；损坏/缺失回落占位（沿既有口径）。

## 批量打标签编排（NFR4.7）

- **三态集合状态机**：选区执行期维护 `completed / failed / pending` 三个 canonicalKey 集合——启动时全 pending；每项走 `find(key) 取最新 tags → mergedTags 并集归一 → upsert`，成功入 completed、抛错入 failed（Pulse 既有 logger 留痕，不静默）。
- **重试语义**：重试集合 = failed ∪ (Esc 中止后的 pending)——与 fd W2 第 5 步逐字一致；操作条呈现 N 总数与失败计数。
- **中止语义**：执行中 Esc 置停止位——不再从 pending 取新项发起，在途当项跑完落态；选区保持供检查/重试；空闲态 Esc 才清选区。
- **并发面**：逐项串行（MainActor 快照语义），无并发写竞争；千级选区为快速本地写，无可打断的半写中间态（upsert 原子性由 C1 承载）。

## 可访问性设计（NFR6.3）

- **键盘**：←→ 大图切换（端点禁用对应方向）/ 空格切换焦点项选中 / Esc 关浮层（浮层开）或清选区（瀑布流焦点）；焦点链与 u4 既有快捷键共存不冲突。
- **VoiceOver**：卡片 label=「名称，设计图，N 个标签」；选中态以 `accessibilityTrait(.isSelected)` 宣告；操作条计数与输入框可读；大图浮层标题=当前图名称+n/总数。
- **类型色双值深浅**：瀑布流不新增类型色面——复用 u4 TypeBadge 既有双值色实现（设计 token），验收归 u4 audit 既有覆盖，u5 不重复钉。
- **双通道选中态**：琥珀描边 1.5 + 勾选角标（非纯色觉传达）。
- **验收**：扩展既有 CuratorUITests GalleryAccessibilityAuditTests 覆盖瀑布流面 + 人工 VoiceOver 走查清单（沿 u4 双层）。
