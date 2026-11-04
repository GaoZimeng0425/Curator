# 代码总结 — u5-design-gallery

## 文件清单

**新建（生产，`Curator/Views/Gallery/DesignGallery/`，全部进既有主应用 target，零新 target/依赖）**
- `MasonryLayout.swift` — 纯函数：列数/列宽档位（夹 220-280pt）、贪心最短列分配、**列归属冻结**（比例修正仅调高度，列数/条目集变化才重算）、未知比例 4:3 默认
- `BatchTagging.swift` — mergedTags 纯函数：逗号分隔解析/空白清洗/与既有 tags 并集归一（沿 normalizedTags 惯例）
- `OverlaySequence.swift` — 快照邻居纯函数：前驱/后继/端点 nil/n 总数
- `BatchTagRunner.swift` — 三态集合状态机（completed/failed/pending）+停止位（执行中 Esc 不取新项、在途当项跑完）+重试=failed∪中止后 pending（NFR4.7 逐字）+逐项写前读最新（find(key) 为合并基线）+失败 Pulse 留痕
- `DesignGalleryModel.swift` — @Observable：分区快照进入、selection 跨滚动/回收保持、切分区清空、浮层快照序列（W3 裁决依据注释在案）、布局冻结编排、批次编排入口
- `DesignMasonryGrid.swift` — 按列懒布局（挂点兑现：DesignSectionRoot+DesignGallerySurface）
- `DesignImageCard.swift` — KFImage(fileURL) 缩略+4:3 占位（解码完成后按实际尺寸修正高度、不重排）+34pt caption+琥珀描边与勾选角标双通道
- `DesignSelectionBar.swift` — N 计数+标签输入+清除+失败内联+执行中锁定
- `LargeImageOverlay.swift` — 缩略先行/原图异步替换渐进+←→（端点禁用）+Esc/遮罩关+n 总数指示

**新建（测试，39 单元+1 UI）**：`CuratorTests/{MasonryLayoutTests(7),BatchTaggingTests(5),OverlaySequenceTests(4),BatchTagRunnerTests(6),DesignGalleryModelTests(12),DesignGalleryPortTests(5)}.swift`

**修改**：`Curator/Views/Gallery/GallerySceneView.swift`（designImage 分支挂点替换）；`CuratorUITests/GalleryAccessibilityAuditTests.swift`（新增 `testDesignGalleryAccessibilityAudit`：瀑布流/操作条/大图浮层三面）；`Curator.xcodeproj/`（xcodegen 重生成物，见偏差 1；project.yml 零改动）

## 红绿结果（TDD）

| 层 | Red 证据（EXIT=65） | Green |
|---|---|---|
| MasonryLayout | 六实现符号全缺（`u5-red-masonry.log`） | 六套件合计 39/39 |
| BatchTagging+OverlaySequence | `cannot find 'OverlaySequence'`（`u5-red-batchtagging.log`） | 同上 |
| BatchTagRunner | `cannot find type 'BatchTagRunner'`（`u5-red-runner.log`） | 同上 |
| PortTests | 同批符号缺失红；真实容器全链一次过 | 同上 |
| Model | `cannot find 'DesignGalleryModel'`（`u5-red-model.log`） | 同上 |
| 视图+audit | `大图浮层未出现`（identifier 未物化——**真实发现**，修复后绿） | Model 12+audit 1 随全量绿 |

## 全量结果与覆盖率

- 全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` → **225/225 全绿**（185 既有零削弱 + 39 新单元 + 1 新 audit；证据 `.build/curator-u5.xcresult`）
- 覆盖率双口径：**u5 新文件 88.8% 合计**（MasonryLayout 96.83 / BatchTagging 100 / OverlaySequence 100 / BatchTagRunner 100 / DesignGalleryModel 93.23 / DesignMasonryGrid 89.83 / LargeImageOverlay 89.73 / DesignImageCard 83.16 / DesignSelectionBar 80.56——全部 ≥80% 目标）；**全 Curator.app target 71.87%**（存量缺口 u1-u4 遗留，u5 净提升 ~2.6pt，口径之争留 build-and-test 门）
- `swiftformat --lint`：0/93 files require formatting；`swiftlint`：**0 error**（评审复跑实测 40 violations/0 serious，全部存量文件；u5 文件 0 违规）

## 未执行的测试

- 无未执行 XCTest（本地即全部）。**体感验收项**（人工层，build-and-test 人门呈报勾选）：①Debug 千条样本→设计图分区滚动 60fps 人验；②⌘点选/空格选中、Esc 三态（关浮层→中止批次→清选区）、大图 ←→ 端点禁用；③VoiceOver：卡片「名称，设计图，N 个标签」朗读、选中宣告（.isSelected）、操作条计数与输入框

## 与计划的偏差（如实）

1. **主偏差（裁决 A 在案）**：计划前提「`sources: [Curator]` 自动收录新文件、无 xcodegen 重生成需要」不成立——pbxproj 为经典 XcodeGen 逐文件引用形态（探针实证：含故意编译错误的文件在重生成前构建通过）。执行 `xcodegen generate`×4（探针收录验证×2、新文件收录×2），project.yml 零改动；pbxproj/xcscheme 重生成列入变更清单。计划的规范性约束（零 yml/零新 target/零新依赖）全部保持。
2. 六套 Red 测试先于分层实现一次性编写（模块同体编译约束下逐层独立 Green 无法呈现）；每层均有可归因 Red 失败行，最终统一 225/225 绿。
3. `beginBatchTagging/retryBatchTagging` 为 async（视图 Task 包裹）：批次全程可 await 是可测性需要，语义不变。
4. audit 真实发现并修复两处可访问性问题：浮层 identifier 需挂内容容器才可被 XCUI 查询；操作条输入框需显式 accessibilityLabel。
5. 重试语义按 Runner 单测钉桩口径（每次 run 重置进度）：重试批次计数按本轮计，已完成项的写入保留（store 侧事实）。
