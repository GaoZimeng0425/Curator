# 单元测试说明 — u5-design-gallery

## 单元测试命令

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/MasonryLayoutTests -only-testing:CuratorTests/BatchTaggingTests -only-testing:CuratorTests/OverlaySequenceTests -only-testing:CuratorTests/BatchTagRunnerTests -only-testing:CuratorTests/DesignGalleryModelTests -only-testing:CuratorTests/DesignGalleryPortTests
```

全量（A 门，Bolt 收尾必跑）：

```bash
xcodebuild test -scheme Curator -enableCodeCoverage YES
```

覆盖率（双口径报告，build-and-test 定稿前两报）：

```bash
xcrun xccov view --report --json .build/curator-u5.xcresult > cov.json
```

## 前置

- 零工程结构变更：全部新文件在既有源码树（`Curator/Views/Gallery/DesignGallery/`），无 xcodegen 重生成、无新 target/依赖。
- audit 扩展并入既有 `CuratorUITests/GalleryAccessibilityAuditTests.swift`（随全量跑）。
- 图片样本沿既有 ImageFixtures 惯例（测试内合成最小 PNG，临时目录即用即清）。

## 套件与锚点

| 套件 | 覆盖 |
|---|---|
| MasonryLayoutTests | NFR3.5 自动层：列数档位/贪心分列/冻结语义（比例修正不重排）/4:3 默认/千条计时 |
| BatchTaggingTests | NFR4.7 解析面：逗号分隔解析/空白清洗/并集归一去重/空输入 |
| BatchTagRunnerTests | NFR4.7 状态机面：三态（成功/失败/中止）/停止位/重试=failed∪中止后 pending/写前读最新/留痕断言 |
| OverlaySequenceTests | fd W3：快照邻居/端点/n 总数 |
| DesignGalleryModelTests | fd W1-W3：快照进入/选区跨滚动保持/切区清空/浮层态 |
| DesignGalleryPortTests | C1 真实容器全链（find→merge→upsert 并集回读）/C3 只读三方法消费 |
| GalleryAccessibilityAuditTests（扩展） | NFR6.3 自动层：瀑布流面 audit（人工 VoiceOver 走查在体感清单） |
