# 约束登记 — bilibili-capture

## 技术约束

| # | 约束 | 来源 |
|---|---|---|
| T1 | 出网必须经 `MetadataFetcher.get()` 唯一收口:GET-only、请求级 8s/资源级 15s 超时、字节封顶、重定向 ≤5 跳——B 站分支(短链解析/API/favicon)全部走此口 | 仓库 NFR7.3 口径,Capture 模块注释 |
| T2 | ATS:仅 https 出网与图床(pic 图床 http 需统一升 https) | macOS 系统约束 |
| T3 | md 是事实来源:条目文件只经 FileStore 原子写;frontmatter 键序由 FrontmatterCodec 固定,未知键 FrontmatterExtra 保真 | project.md Forbidden(2026-10-27) |
| T4 | ItemType 是闭集(存量保留,不扩展):视频特化走独立键(author/duration),不加新类型 | design/requirements-20261104 §需求 |
| T5 | 样式值只准住 Design.swift,视图层零魔法数(时长角标等新样式需进 token) | DESIGN.md §0 |
| T6 | 构建配置只改 project.yml 再 xcodegen;永不手改 pbxproj/xcscheme | project.md Mandated |
| T7 | 唯一第三方依赖 Kingfisher;本意图零新增依赖(播放器用系统 WKWebView) | team.md Code Style |
| T8 | 播放器 WebView 必须开 JS,不复用关 JS 的正文渲染复用池;独立实例懒加载 | 仓库 MarkdownHTML 现状 |

## 组织约束

| # | 约束 | 来源 |
|---|---|---|
| O1 | 单人 + AI 协作;节奏自定,沟通只在审批关卡 | 意图声明 Q5/Q6 |
| O2 | 测试执行口径:默认不跑任何测试(单测/e2e),用户点名才跑;验证=xcodegen+build 过 + 用户眼验。与 team.md TDD/覆盖率姿态存在张力,构造阶段入口裁决 | 仓库 AGENTS.md(2026-11-12 用户指令) |

## 监管约束

| # | 约束 | 来源 |
|---|---|---|
| R1 | 无监管要求;B 站服务条款口径=仅公开元数据 + 官方嵌入播放器,不做账号自动化/弹幕/下载 | 可行性问卷 Q2(代答) |

## 云/环境约束

不适用——本机即唯一环境,无 AWS/云设施(unified-library 意图先例)。
