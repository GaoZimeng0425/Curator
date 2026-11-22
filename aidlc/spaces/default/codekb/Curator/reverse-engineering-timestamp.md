# Reverse Engineering Timestamp

## Run Record

- Date: 2026-11-22
- Commit: b7aafaf5d1c139fe928e571509bd1fb885a2bad8
- Note: 工作区在该 commit 之上有未提交改动（extension/ 整目录删除、extractor/ 新增未跟踪、pairing 文件删除等 2026-11-22 改造）；本次扫描与 fingerprint 均按磁盘现状。

## Scope of Analysis

```yaml
scope_version: 1
kind: full
intent: 261122-android-viewer
fingerprint: 1c4ebf77946c1c23c3ff587e36f50e36abfb32cb
analyzed:
  paths:
    - ./
  components:
    - WikiLibrary
    - FileStore
    - FrontmatterCodec
    - WikiQuery
    - WikiTree
    - WikiCaptureService
    - MetadataFetcher
    - CaptureServer
    - MultipartParser
    - ChannelDirectoryStore
    - ImageStore
    - WikiMCPServer
    - WikiMCPTools
    - WikiMCPForwarder
    - ShareExtension
    - ExtractorBundle
    - QuickCapturePanel
    - GlobalHotkeyCenter
    - WebArticleExtractor
    - FrontmostSource
    - WikiSceneUI
    - SettingsUI
    - ThemeDesign
    - SupportCaches
    - LegacySwiftDataCore
    - BuildPipeline
shallow:
  paths:
    - Curator/Views/Wiki/（除 WikiSceneView 外的视图实现，读文件头与结构定职责）
    - Curator/Theme/Design.swift（令牌清单未逐项读）
    - Curator/Migration/（除 MigrationRunner 外的支持文件）
    - Curator/Parsing/DailyReportParser.swift
    - CuratorTests/ 与 CuratorUITests/（按文件名与用例计数盘点）
    - extractor/tests/extractor.test.ts
    - design/（设计过程文档）
```
