# 安全测试说明 — build-and-test

## 自动层（既有断言，随全量/套件跑）

| 目标 | 承载 | 断言 |
|---|---|---|
| NFR7.7/7.9 token 控制集 | CaptureServerTests | 恒定时间比对实现约定/401 字节级一致/启动轮换/退出删除 |
| NFR7.11 pairToken | CaptureServerTests（u7 扩展） | 双凭据 200/401 字节级一致/重置失效/pair.json 0600 |
| NFR7.7 零出网 | ShareSubmissionTests | 接缝 host==127.0.0.1 断言+符号扫描 |
| NFR7.10 extension 目的地 | extension vitest captureClient | 白名单断言+favicon 唯一豁免 |
| NFR7.8 通道不可信 | MultipartParserTests+CaptureServerTests | 部件白名单/未知键暂存/10MB 413 |
| NFR7.1-7.6 本地性 | 各单元符号扫描/URLProtocol stub | 网络面白名单 |

## 静态检查

- `swiftlint` 0 error（含 no-console 类规则由 eslint 承载 extension 侧）
- `cd extension && npx eslint .`（no-console=error 日志卫生）

## 说明

本地单机应用无 SAST/DAST 部署面；安全验证以契约断言（鉴权/边界/白名单）+ 静态检查承载，全部自动执行。
