# 单元测试说明 — u7-browser-extension

## 单元测试命令（双栈）

Swift 扩展套件（随全量跑，scoped 验证用）：

```bash
xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureServerTests -only-testing:CuratorTests/CaptureServiceTests
```

extension 全部（vitest，含 coverage）：

```bash
cd extension && npm test -- --coverage
```

全量（A 门，Bolt 收尾必跑）：

```bash
xcodebuild test -scheme Curator -enableCodeCoverage YES -resultBundlePath .build/curator-u7.xcresult
cd extension && npm test -- --coverage
```

A′ 构建（extension 类型检查门）：

```bash
cd extension && npm run build
```

覆盖率（四口径报告）：Swift `xcrun xccov view --report .build/curator-u7.xcresult`（u7 增量+全 target 两口径）；extension vitest --coverage 输出（新文件行覆盖）。

## 前置

- extension 首次需 `cd extension && npm install`（node_modules gitignore，不入库）。
- Swift 新文件（PairTokenStore.swift）需 `xcodegen generate` 收录后跑测试。
- pairToken 用例沿 ServerFixtures 基路径注入惯例（临时目录，零真实容器副作用）。

## 套件与锚点

| 套件 | 覆盖 |
|---|---|
| extension vitest popupState | NFR2.4/6.4：五原因全转移+ariaLive 映射+1s 停留语义 |
| extension vitest captureClient | NFR2.4/7.10：multipart 构造+2s 超时+目的地断言（favicon 唯一豁免） |
| extension vitest pairing | fd W1：配对串解析容错+GET /health 三态校验 |
| extension vitest typeInference | fd W2：u2 规则 TS 复刻表匹配（仅展示） |
| extension vitest extractor | NFR3.6：静态 fixture 提取/空正文 null/3s guard 双路径（fake timers） |
| Swift CaptureServerTests（扩展） | NFR7.11：pairToken 200/401 字节级一致/重置失效/pair.json 0600/双端点双凭据 |
| Swift CaptureServiceTests（扩展） | Q2=A：body/title/favicon 进条目回读/favicon 落盘/无字段零变化 |
| 体感清单（人工层） | ①配对→②popup 收录两态+右键→③正文可读+降级→④重置失效→⑤键盘走查 |
