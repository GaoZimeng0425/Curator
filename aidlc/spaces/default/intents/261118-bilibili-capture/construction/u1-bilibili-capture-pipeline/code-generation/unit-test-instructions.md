# 单元测试说明 — u1-bilibili-capture-pipeline

## 框架与配置

- 既有 XCTest(project.yml 测试 target `CuratorTests`,临时目录注入、零磁盘副作用惯例);无新配置文件。

## 本单元精确命令(点名时执行;默认不执行——测试契约 custom 口径/AGENTS.md 2026-11-12)

```bash
xcodebuild test -scheme Curator \
  -only-testing:CuratorTests/BilibiliVideoLinkTests \
  -only-testing:CuratorTests/MetadataFetcherBilibiliTests \
  -only-testing:CuratorTests/BilibiliShortLinkResolutionTests \
  -only-testing:CuratorTests/WikiCaptureServiceBilibiliTests \
  -only-testing:CuratorTests/WikiFrontmatterCodecTests \
  -only-testing:CuratorTests/WikiFrontmatterVideoFieldTests
```

(全量套件执行属 build.sh 门 A;本文件命令只覆盖本单元新增/增补的用例;`-only-testing` 按类名选择,与文件名非一一对应。)

## 覆盖目标

- 80% 行覆盖率为**目标值**(发布门 `-enableCodeCoverage YES` 留档人工查看;无阈值门)。

## 桩与夹具

- MetadataFetcherBilibiliTests:fixture 驱动(内联 JSON 字面量:code0 全字段/-404/其它 code/缺 code 字段/缺键/http 图床/协议相对/超长),不真出网(解码函数纯输入输出);
- BilibiliShortLinkResolutionTests(2026-11-19 两轮评审钉法):URLProtocol 桩两形态——「终态响应携带最终地址」(b23 请求直接回 response.url=视频页的终态 200,模拟生产自动跟跳后的单次回调;断言全程无视频页物理请求,复审 N-01)与 NoAutoRedirectDelegate 手动 3xx 逐跳;
- WikiCaptureServiceBilibiliTests:注入桩 fetcher(既有 `MetadataFetching` 协议),临时目录库(`FileStore(root:)` 临时根);
- 断言钉桩点见 code-generation-plan.md Step 6。

## 数据管理

- 全部用例零磁盘副作用(内存/临时目录);不触碰「文稿」授权面(不跑即不触发)。
