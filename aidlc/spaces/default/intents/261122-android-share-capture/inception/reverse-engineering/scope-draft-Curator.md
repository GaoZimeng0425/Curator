# Reverse Engineering Timestamp

## Run Record

- Date: 2026-11-22
- Commit: ad1250f067fee61b1876293aaa56f33218a3d527
- Note: 全量重扫（整体替换）。上一轮 CodeKB 为同日上午扫描（b7aafaf 磁盘态，随 33d3307 提交）；本轮源码增量 = ad1250f（Curator/RemoteRead/ 六文件、android/ 整工程、README.md、CuratorApp/SettingsPanes/SettingsView/WikiLibrary 适配改动），其余源码与上午扫描磁盘态一致（git diff 核验）。本轮深读全部增量面 + 按上午结论复核未变区；tag v0.2.0（build 39）。

## Scope of Analysis

```yaml
scope_version: 1
kind: full
intent: android-share-capture
fingerprint: c132def310e3c92001256cfd932c7a7a93eec60f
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
    - RemoteReadAPI
    - AndroidReader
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
    - CuratorTests/ 与 CuratorUITests/（除 RemoteReadTests 外按文件名与用例计数盘点）
    - extractor/tests/extractor.test.ts（用例计数与断言口径抽查）
    - design/（设计过程文档）
```
