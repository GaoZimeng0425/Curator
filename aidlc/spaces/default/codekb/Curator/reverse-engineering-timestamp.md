# Reverse Engineering Timestamp

## Run Record

- Date: 2026-10-26
- Commit: 4cd7d738018486f8769652609183119452c9ba27

首次全量扫描(Standard 深度):16 个 Swift 源文件、20 个测试用例、5 个 fixtures 逐行读完;构建配置(project.yml 及生成物)与 DESIGN.md 一并核对。扫描明细见同 intent 的 `inception/reverse-engineering/developer-scan.md`。

## Scope of Analysis

```yaml
scope_version: 1
kind: full
intent: unified-library
fingerprint: b8f1e70c48c1ee96a5c533430ac325d6388b3209
analyzed:
  paths:
    - ./
  components:
    - "CuratorApp(App 入口与组合根)"
    - "AppModel(UI 状态机)"
    - "LibraryQuery(查询层)"
    - "LibraryStore(资料库镜像)"
    - "UserStateStore(用户状态库)"
    - "DirectoryWatcher(目录监听)"
    - "DailyReportParser(日报解析器)"
    - "Domain Models(领域模型)"
    - "MainSplitView(主分栏)"
    - "SidebarView(侧栏)"
    - "GalleryView(画廊)"
    - "ProjectListView(收件箱列表)"
    - "ProjectDetailView(详情浮层)"
    - "ProjectCard / ProjectRow(卡片与行)"
    - "Shared Components(共享组件)"
    - "SettingsView(设置)"
    - "Design Tokens(主题令牌)"
shallow:
  paths:
    - Curator.xcodeproj/project.pbxproj
    - Curator.xcodeproj/xcshareddata/xcschemes/Curator.xcscheme
```
