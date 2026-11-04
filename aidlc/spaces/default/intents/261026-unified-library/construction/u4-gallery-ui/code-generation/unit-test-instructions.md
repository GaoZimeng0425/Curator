# 单元测试说明 — u4-gallery-ui

## 测试框架与配置

- 沿用 XCTest target `CuratorTests`；Model 套件 @MainActor、视图行为套件按需；audit 用例用 `XCUIApplication.performAccessibilityAudit`（macOS）。
- 无 UI 快照框架（体感项走人工验收清单）；挂起接缝（C2 refetch/C3 只读面/C1 tagCounts/inference）以注入协议 + 桩实现测试。

## 本单元的测试命令（首个 Red 前已验证可跑）

Runner 验证（Step 2）：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/UnifiedQueryTests
```

本单元测试命令：

```bash
xcodebuild test -scheme Curator \
  -only-testing:CuratorTests/GalleryModelTests \
  -only-testing:CuratorTests/CapturePanelModelTests \
  -only-testing:CuratorTests/GalleryPortInjectionTests \
  -only-testing:CuratorTests/GalleryViewBehaviorTests \
  -only-testing:CuratorTests/GalleryAccessibilityAuditTests
```

## 覆盖率目标

- 80% 硬门槛（全项目）；xccov 双口径呈报（全 target / U4 新增文件）；挡合入口径按全项目留开项在 build-and-test 人门定夺。

## Mock/Stub 指引

- 挂起接缝：`GallerySeams.swift` 注入协议的桩实现（refetch 桩返回 updated/unchanged、C3 占位实现返回 nil 路径触发占位符分支、tagCounts 桩返回固定 top12、inference 闭包注入）。
- C1 端口：inMemory 实现（U1 模式）；C2 submit 桩覆盖 created/existing/degradedMetadata 三分支。

## 测试数据管理

- 千条合成样本复用 U1 `LibraryCoreBuilder`；退役清单内删除的收件箱断言在 code-summary 逐条记录（ADR-005 裁决依据）；其余既有用例保持绿。
