## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T09:18:50Z
**Iteration:** 1
**Verdict Dictated:** no

评审对象绑定 `git rev-parse --short HEAD` = 4cd7d73；评审范围为 u5-design-gallery 的 nfr-design 四件（security-design.md 为 review artifact、performance-design.md、logical-components.md、traceability.json）对其上游（nfr-requirements 三件、functional-design 两件、contract-summary C1/C3）与三个集成点代码文件的对抗性核对。

### 逐项核对结果（可检验证据）

- **traceability**：upstream_ids 恰为本单元 nfr-requirements 的三行细目 NFR3.5/NFR4.7/NFR6.3（security-requirements 逐行核对无遗漏子号；NFR7 声明沿用不铸新号在案），三条 coverage 全 OK 且 target 逐条指向真实存在的方案节（performance-design「布局与虚拟化/缩略图与大图渐进/验证设计」、security-design「批量打标签编排/可访问性设计」），无 GAP、无空指。
- **NFR3.5 一致**：列归属冻结（比例修正只调高度、列数或条目集变化才全量重算）与 performance-requirements 及 fd W1 第 3-4 步逐条对上；渐进（缩略先行、原图异步替换、切换不阻塞）、双层验证（MasonryLayoutTests 纯函数计时+冻结断言；Debug 千条人验——Debug 菜单「注入千条样本」在 Curator/App/CuratorApp.swift:105 与 SampleLibrary.stressDrafts 已核实在案）一致；KFImage(fileURL) 为既有通道（GallerySceneView.swift ItemDetailImage 现行用法）。
- **NFR4.7 一致**：三态集合（completed/failed/pending）、重试集合=failed∪(Esc 中止后 pending)=「全部未完成项」、停止位（在途当项跑完落态）、选区保持、空闲态 Esc 才清选区——与 security-requirements NFR4.7 行及 fd W2 第 4-5 步逐字一致；「MainActor 快照语义、无并发写竞争」与 Curator/Stores/ItemStore.swift 的 @MainActor 标注相符；「upsert 原子性由 C1 承载」与 ItemStore.upsert 失败 rollback 路径相符。
- **NFR6.3 一致**：键盘映射（←→ 端点禁用、空格选中、Esc 双态）、VoiceOver 卡片 label（名称+类型+标签数，designImage 分区实例化为「设计图」）、双通道选中态（琥珀描边+勾选角标）与 frontend-components 可访问性基线一致；audit 扩展指向的 GalleryAccessibilityAuditTests 为既有套件（CuratorUITests/GalleryAccessibilityAuditTests.swift 在案）。
- **组件边界**：logical-components 五件与 frontend-components 组件层级对应（LC-5 视图层四组件、TriStateView 为 u4 沿用不入 u5 清单，合理）；纯函数内核沿 GalleryContentKit 惯例零依赖声明成立；测试边界表四套新套件命名合 CuratorTests 惯例（GalleryViewBehaviorTests 先例），「Pulse 留痕断言」可沿 ItemStoreLogging 注入探针先例（LibraryCoreStoreTests.RecordingItemLog、CaptureServiceTests.ProbeLog）落地。
- **接缝真实**：C1 find/upsert/snapshot 签名（Curator/Ports/LibraryCorePort.swift）、C3 三方法 resolve/thumbnailFileURL/libraryLocation（GallerySeams.swift ImageReading，含 thumbnailFileURL??resolve 缺图回落——设计口径与之逐字同形）、Pulse logger（Support/PulseLog.swift，u2/u3 已用）均核实。
- **无越界**：不重做 u4 搜索/筛选/其余分区（designImage 分支替换口径贯穿）；零新增依赖、零新网络面、零新写路径。
- **阶段约束**：四件均为设计级 prose/表格，无实现级代码。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Minor | nfr-design/security-design.md 可访问性设计（NFR6.3）VoiceOver 子句 | 「选中态 accessibilityTrait 告inder」为损坏词（应为「宣告」），该 VoiceOver 条款在 review artifact 中不可读 | 修为「选中态经 accessibilityTrait(.isSelected) 宣告」 | New |
| R-02 | Minor | nfr-design/security-design.md 可访问性设计（NFR6.3）与 nfr-design/traceability.json NFR6.3 行 | 需求行末子句「类型色双值深浅正确」（security-requirements NFR6.3 行与 frontend-components 可访问性基线均在案）在设计中零落点——键盘/VoiceOver/双通道/audit 均未涉及，traceability 却整体标 OK | 在 NFR6.3 节补一句适用口径（沿 u4 类型色板双值，或说明 designImage 单类型分区下该子项的处理），否则收窄 NFR6.3 行删去该子句 | New |
| R-03 | Minor | nfr-design/performance-design.md 布局与虚拟化（NFR3.5）占位高度 | 「已知比例用真值」的比例来源未定：C1 LibraryItem 无尺寸字段、C3 三方法不含尺寸元数据、Kingfisher 加载前亦不可得——首屏「已知比例」当前无任何接缝可依 | 写明比例获取途径（如缩略图头部信息预读并缓存），或明确退化为「首帧前一律 4:3、解码后按冻结策略仅修高度」 | New |
| R-04 | Minor | nfr-design/security-design.md 批量打标签编排（NFR4.7）边界沿用节 | 「写只经既有 C1 upsert（逐项、BR1.4 语义）」与已实现代码标签有偏差：ItemStore 中 BR1.4 显式更新是 update(canonicalKey:applying:)，upsert 命中既有键走判重归并（appendTags 并集、不覆盖内容字段）。find→merge→upsert 的并集结果等价正确，但「BR1.4 语义」命名易把实现者引到另一方法 | 该句钉到已实现接缝：写明走 upsert 命中归并（ItemChange(appendTags:) 并集语义）或 update(appendTags:)，二选一落字 | New |
