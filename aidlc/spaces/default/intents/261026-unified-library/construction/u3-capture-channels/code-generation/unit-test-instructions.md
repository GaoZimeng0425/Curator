# 单元测试说明 — u3-capture-channels

## 单元测试命令

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/ImageStoreTests -only-testing:CuratorTests/ChannelDirectoryTests -only-testing:CuratorTests/MultipartParserTests -only-testing:CuratorTests/CaptureServerTests -only-testing:CuratorTests/ShareSubmissionTests
```

全量（A 门，Bolt 收尾必跑）：

```bash
xcodebuild test -scheme Curator -enableCodeCoverage YES
```

覆盖率（双口径报告，build-and-test 定稿前两报）：

```bash
xcrun xccov view --report --json .build/curator.xcresult > cov.json
```

## 前置

- xcodegen 重生成后两 target 可编译（ShareExtension + 主应用，entitlements 同 App Group）。
- 回环测试无需网络授权（127.0.0.1 监听/连接不触发 macOS 网络隐私提示）。
- 图片样本为测试内合成字节（最小合法 PNG），零真数据；临时目录即用即清。

## 套件与锚点（对齐 T7①-⑥）

| 套件 | 覆盖 |
|---|---|
| ImageStoreTests | T7②：原子写零残留/回落/missing/白名单归一 |
| ChannelDirectoryTests | T7③：0600/读回/删除/轮换（基路径注入） |
| CaptureServerTests | T7①：全响应面+401 字节级一致+5s 两可断言；T7④：degraded 注入+进程内直调照常 |
| MultipartParserTests | 白名单/未知部件/超限先 413 |
| ShareSubmissionTests | T7⑤：五路失败态+回环 host 断言；T7⑥：失败态映射纯函数；零出网符号扫描 |
