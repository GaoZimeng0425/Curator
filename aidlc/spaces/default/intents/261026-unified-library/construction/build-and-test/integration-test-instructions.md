# 集成测试说明 — build-and-test（Standard 策略）

## 跨单元交互面清单（既有套件已承载的边界）

| 边界 | 承载套件 | 断言要点 |
|---|---|---|
| C1 端口（u1↔u2/u4/u5/u6） | LibraryCorePortTests/CaptureServiceTests/GalleryPortInjectionTests/DesignGalleryPortTests/MigrationRunnerTests | inMemory 容器行为/upsert 归并/mark/upsert 增补字段 |
| C2 submit（u2↔u3/u4/u7） | CaptureServiceTests（含 u7 三字段增补） | 类型识别→判重→抓取→upsert；扩展侧 body/title/favicon 优先 |
| C3 只读面（u3↔u4/u5） | ImageStoreTests/GalleryPortInjectionTests/DesignGalleryPortTests | resolve/thumbnail 回落链/占位 |
| C4 HTTP（u3↔u7/ShareExtension） | CaptureServerTests（含 u7 pairToken 双凭据） | 回环全响应面/401 字节级一致/5s 两可/双凭据 |
| 迁移→新库（u6↔u1） | MigrationRunnerTests | 归并结果不变/幂等重试 |
| extension↔C4（u7） | extension vitest captureClient/pairing + Swift CaptureServerTests | multipart 构造/2s 超时/GET /health 三态/pairToken 生命周期 |

## 运行命令

跨单元边界由各单元 scoped 命令与全量承载（本阶段无独立集成 target——本地单机应用，集成即「单元套件内的真回环/真容器用例」）：

```bash
xcodebuild test -scheme Curator -enableCodeCoverage YES -resultBundlePath .build/bat-final.xcresult -quiet
cd extension && npm test -- --coverage
```

## 覆盖目标

单元增量全部 ≥80%（各 code-summary 在案）；全 target 口径见 build-and-test-summary 裁决行。

## 测试数据

全部合成（LibraryCoreBuilder/LegacyFixtures/ImageFixtures/静态 HTML fixture/最小 PNG）；零真数据零磁盘副作用（临时目录随测随弃）。
