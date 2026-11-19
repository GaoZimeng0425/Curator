# 单元测试说明 — u3-inline-player

## 框架与配置

既有 XCTest;无新配置。

## 本单元精确命令(点名时执行;默认不执行——测试契约 custom/AGENTS.md)

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/InlinePlayerTests
```

## 覆盖目标

80% 行覆盖率为目标值(发布门留档人工查看)。

## 桩与夹具

- 值驱动三纯函数(videoSupport/shouldBecomeUnavailable/allowsMainFrameNavigation):直接断言输入输出,零网络零 WebView;
- token 存在性断言;
- WebView 行为(导航代理/dismantle)属眼验面(用户检查点),不做 UI 测试。

## 数据管理

纯内存断言,零磁盘副作用。
