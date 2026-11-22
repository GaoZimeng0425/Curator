# Dependencies — Curator

## 外部依赖（三方库）
完整版本与用途见 `technology-stack.md` 的两张表。摘要：
- Swift（SPM）：Kingfisher（图片缓存）、Pulse/PulseUI（本地错误留痕）、swift-cmark（Markdown→HTML）——共 3 个生产依赖，无网络 ORM/响应式/日志框架等冗余依赖。
- npm（extractor）：生产仅 @mozilla/readability + turndown 两个；开发五件（tsc/vitest/rolldown/prettier/jsdom）。
- 无 CocoaPods/Carthage、无 monorepo workspace、无嵌套 npm 包（extension/ 已删，工作区未提交）。

## 内部跨包依赖（target 间）
- **Curator → ShareExtension**：app-extension 依赖（自动进 PlugIns，主 app 嵌入 .appex）。
- **共源 membership（project.yml）**：
  - 编进主 target：`ShareExtension/ShareSubmission.swift`、`ShareExtension/ShareFailureReason.swift`（CuratorTests 在单元宿主里直测扩展进程逻辑）；
  - 编进扩展 target：`Curator/Capture/CaptureTypeInference.swift`、`CapturePayload.swift`、`Models/LibraryItem.swift`、`Models/UserMark.swift`、`Models/ProjectStatus.swift`、`Models/URLNormalizer.swift`、`CaptureChannels/ChannelDirectoryStore.swift`（类型预览与通道目录共源；绝不拖主应用 UI/服务进扩展进程）。
- **CuratorTests → Curator**：TEST_HOST 宿主主应用（`SWIFT_DEFAULT_ACTOR_ISOLATION: nonisolated` 测试侧）。
- **Curator/Resources/extractor-bundle.js ← extractor**：`scripts/build-extractor.sh` rolldown 产物（手动构建、提交进仓；App 构建不依赖 node）。

## 运行期跨进程依赖
- ShareExtension ⇄ Curator 主应用：channel.json（App Group 镜像，尽力而为）+ 回环 POST /capture。
- `Curator --mcp` ⇄ Curator 主应用：channel.json（App Support 主端点）+ 回环 POST /mcp；应用未运行时转发进程独立兜底应答。
- 出网点（全部 GET、显式钉死方法）：MetadataFetcher（页面/API/favicon）、PreviewPageFetcher（预览图 head）、LogoStore.ensure（惰性 favicon）、Kingfisher（图片下载）。

## 磁盘布局依赖（进程间共享契约）
| 路径 | 归属 | 说明 |
|---|---|---|
| `~/Curator/`（可改） | FileStore | 资料库根：`_inbox/`、`images/`、主题目录树 `.md` |
| `~/Library/Application Support/Curator/channel.json` | ChannelDirectoryStore | 主端点（0600，start 写/stop 删） |
| App Group 容器 channel.json | ChannelDirectoryStore | 扩展读的尽力镜像 |
| `~/Library/Application Support/Curator/pending-moves.jsonl` | PendingProposalStore | agent 建议归位（GUI 与 --mcp 双进程读写） |
| `~/Library/Application Support/CuratorLibrary.sqlite` | LegacySwiftDataCore | 旧库只读冷备 + 一次性导出源 |
| `~/Library/Caches/Curator/logos`、`.../preview-urls` | SupportCaches | 可清缓存 |
| `~/Library/Application Support/Curator/images/` | ImageStore | 旧画廊图片库（含 original/ + thumbnails/） |

## 循环引用
扫描未发现文件级循环 import；跨层方向单一（Views → WikiLibrary/WikiCaptureService → FileStore/MetadataFetcher；CaptureServer → WikiCaptureService）。LegacySwiftDataCore 与新文件树域只在 WikiExporter/Migration 单向触及。
