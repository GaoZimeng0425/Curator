# Reverse Engineering Timestamp

## Run Record

- Date: 2026-11-18
- Commit: d61cc06573b0844b6c6662d94bfb4eae9a2d2495

（全量重扫：既有 CodeKB 的 SwiftData/LibraryStore 旧架构描述已废弃，本次 9 件产物整体替换。扫描覆盖面、跳过项与交接结论见 `inception/reverse-engineering/developer-scan.md`。）

## Scope of Analysis

```yaml
scope_version: 1
kind: full
intent: 261118-bilibili-capture
fingerprint: 81c95c5e929ca72dfb77c562a0d454c250dd395d
analyzed:
  paths:
    - ./
  components:
    - CuratorApp（组合根与菜单/启动参数）
    - MainWindowPresenter
    - WikiLibrary
    - FileStore
    - FrontmatterCodec
    - WikiItem（值模型与 WikiID/WikiSlug）
    - WikiQuery
    - WikiTree
    - WikiCaptureService
    - MetadataFetcher
    - CaptureTypeInference
    - CapturePayload（C2 契约形状）
    - URLFixup / URLNormalizer
    - CaptureServer
    - CaptureServerEngine / Connection
    - MultipartParser
    - ChannelDirectoryStore / PairTokenStore
    - WikiMCPServer
    - WikiMCPTools / WikiMCPToolDefinitions
    - WikiMCPForwarder
    - AgentManual / AgentHints
    - PendingProposalStore
    - QuickCaptureCenter / QuickCapturePanel / WikiQuickCaptureView
    - GlobalHotkeyCenter
    - WikiSceneView（场景与键盘层）
    - WikiListView
    - WikiGridView / WikiGridCard
    - WikiDetailView
    - MarkdownHTML / MarkdownBodyView（WKWebView 渲染层）
    - WikiSidebarView / PendingConfirmSheet
    - SiteLogoView / LogoStore
    - PreviewImageResolver / PreviewPageFetcher
    - Design（设计令牌）
    - SettingsView / SettingsPanes
    - ShareExtension（ShareViewController / ShareSubmission / ShareFailureReason）
    - 浏览器扩展 extension/（WXT MV3）
    - 旧架构遗留层（SwiftData/迁移/日报解析）
shallow:
  paths:
    - Curator/Theme/Design.swift 中段数值令牌逐项
    - Curator/Views/Wiki/WikiListView.swift 400 行以后纯布局段
    - Curator/Views/Wiki/WikiDetailView.swift 400 行以后纯布局段
    - Curator/Parsing/DailyReportParser.swift 正则实现细节
    - extension/entrypoints/popup/main.ts
    - extension/entrypoints/options/main.ts
    - design/
```
