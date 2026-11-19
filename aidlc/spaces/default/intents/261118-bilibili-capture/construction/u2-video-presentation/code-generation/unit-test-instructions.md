# 单元测试说明 — u2-video-presentation

## 框架与配置

既有 XCTest;无新配置。

## 本单元精确命令(点名时执行;默认不执行——测试契约 custom/AGENTS.md)

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/VideoPresentationTests
```

## 覆盖目标

80% 行覆盖率为目标值(发布门留档人工查看)。

## 桩与夹具

- 值驱动:shouldShow/metaSegments 均纯函数,直接断言输入输出(无网络无磁盘);
- token 存在性:断言 Design 常量可访问且值符合规格(防误删);
- 无 UI 快照测试(仓库无此设施;界面效果用户眼验)。

## 数据管理

纯内存断言,零磁盘副作用。
