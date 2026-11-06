# Curator 主窗口视觉方向探索 · spec(2026-11-05)

> 产出：6 缩略图 + 3 个完整 HTML 方向稿（单文件），1440×810 统一尺寸，内容完全一致、只换设计。
> 流程：huashu-design 三方向门。三版选定后才翻译进 SwiftUI/`Design.swift`。翻译是机械步骤，不在本稿裁决。

## 项目是什么

Curator = 个人藏品的 LLM Wiki（macOS 原生应用，SwiftUI）。主窗口三栏：侧栏（资料库常驻入口 + 磁盘目录树 + 高频标签）| 条目列表（搜索过滤）| Markdown 预览/编辑。键盘优先（⌘⇧C 收录、⌘F 搜索、↩ 打开）。766/762 条收藏（GitHub 项目/文章/视频/设计图/技术栈），md 文件树为事实来源，agent 经 MCP 归位整理。

## 受众与场景

- 一个人用（你），重度终端/Claude Code 用户；每天收 + 随手逛 + 周末喊 agent 整理。
- 副屏极客工作流：Herdr/Claude Code 常驻一个 Claude 实例在清理 Curator。

## 核心信息

树 = 归属（看得见）· 待整理角标 = 闭环催化剂 · 计数一律 mono · 收录/整理不过脑子过手。

## 情感基调

精密 · 冷静 · 有力（用户参考偏好：Linear / Raycast / 现代工具）。
病灶清单（用户原话归纳）：太暗太平、没层次、太素没个性、不像原生应用、没有审美、不够简洁明了。
胆量授权：激进一点也行。

## 已知约束

- macOS 桌面应用模拟：窗口 1495×712 居中于 1440×810 画布（统一视口截图 1440×810）。
- 三版同内容仅换设计；真实数据（目录树/条目名/计数）；中文内容。
- 详情面板必须能放 Markdown 正文（rippled 的 README 摘录）。
- 琥珀金 (#C9A028) 是否保留由各方向自定（它是 v6 基因，不是铁律）。

## 内容素材（三版同用）

| 位置 | 内容 |
|---|---|
| 全部/762 · 星标/0 · 待整理/3（琥珀缺口角标） |
| 目录树 | 安全隐私 80 · 开发 153 · 应用 185（Android 51 / macOS 134）· 影音 28 · 游戏 18 · 阅读写作 5 · AI 290（Agent 130）|
| 标签 | 开源替代 210 · AI 145 · 开发者工具 139 · GPL 128 · 效率 110 |
| 列表（rippled 选中） | XRPLF/rippled ★☆ · Yuzu Sync · slidesense · Usage for Claude + ChatGPT 4.0 · Fluent 2 · Screen Studio 4.0 · Riverside Agents · Modelpeers · Hamdori |
| 详情（rippled） | @type 产品 · decentralized cryptocurrency blockchain daemon for the XRP Ledger…；正文摘录 2 段；徽标 G（github favicon 兜底）|

## 输出格式（必填，三版可比）

单文件 HTML；视口 1440×810；正文 ≥14px；标签 ≥12px；对比度 ≥4.5:1。
