# 性能测试说明 — build-and-test

## 自动层（既有计时断言，随全量跑）

| 目标 | 承载 | 阈值 |
|---|---|---|
| NFR1.1/1.2 搜索端到端 | LibraryCoreBenchmarkTests/GalleryModelTests | 千条 <200ms 数据侧 / UI 侧 |
| NFR2.1 面板唤起 | CapturePanelModelTests | <300ms 数据就绪 |
| NFR3.1 千条快照 | LibraryCoreBenchmarkTests | 预算内 |
| NFR3.5 瀑布流分列 | MasonryLayoutTests | 千条 O(n) 计时+冻结断言 |
| NFR2.4 extension 2s 窗口 | extension vitest captureClient | fake timers 超时臂 |

## 手动层（体感人验清单，build-and-test 人门勾选）

1. 千条画廊网格滚动 60fps（u4 NFR3.2）
2. 千条瀑布流滚动 60fps（u5 NFR3.5）
3. ⌘⇧C 面板唤起体感（u4）
4. extension popup 打开/提交体感（u7）

手动层验证属人门勾选项（无头 XCTest 测不了真实帧率——双层口径既定分工）；不阻塞自动门，未勾在门上呈报。
