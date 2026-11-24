# Business Overview — Curator

## 业务域
Curator 是一款 **macOS 个人藏品库（personal collection wiki）**：把日常收集的链接、文章、视频、设计图、技术栈条目统一收进一个 **Markdown 文件树**（默认 `~/Curator`），再由人或 AI agent 把待整理条目归位到主题目录。文件树是唯一事实来源；应用只是文件树的读写面。单机、零账号、零云依赖（NFR7.1 零网络基调：出网仅限收录时的元数据抓取）。当前版本 v0.2.0（tag，build 39）。

## 目的
- 「收下只要一秒」：任何入口（热键面板 / 拖拽 / 分享菜单 / MCP create）一键收录，类型识别、判重、元数据抓取全自动，没有必填字段。
- 「整理交给 agent」：AI agent 经 MCP 读 `_inbox/`、高置信直接归位、拿不准提交建议（propose_move），人只在 App 里拍板（待确认清单）。
- 「读面像本地 Wiki」：三栏界面（目录树/标签/星标侧栏 + 列表/网格 + 详情），正文按 GitHub 同款管线渲染，B 站视频可内嵌播放。
- 「手机上也能看」（v0.2.0 新增）：Android 手机/pad 经 Tailscale 私网扫码直连 Mac，只读远程浏览整个资料库（Curator Reader），无离线副本、无写路径。

## 关键功能
1. **收录（capture）**：URL / 图片字节 / 纯名称三态载荷；canonicalKey（URL 归一或 `manual/<type>/<title>`）判重，id = SHA256 前 4 字节 hex（8 位）；GitHub 仓库走 API 三 GET（名字/描述/README 正文）；B 站视频 BV/av/b23 归一到 canonical BV 页并补全标题/封面/时长/UP 主/简介；通用页面抓 head 区元数据 + favicon；App 内正文提取（离屏 WKWebView + 共享 extractor bundle，落库后异步回填）。
2. **整理（organize）**：`_inbox/` 待整理区；move 建目录归位（唯一建目录口子）；propose_move 建议清单（`pending-moves.jsonl`，App 内逐条采纳/否决）；delete = 移入系统废纸篓（可恢复）。
3. **读面（read）**：列表（卡片 + 吸顶时间分节）与网格（预览图卡片，详情浮右侧浮层）双布局；多词 AND 加权搜索（标题 100/标签 60/链接 40/描述 30/正文 10）；详情支持编辑、星标、状态四段（wants/tried/using/abandoned）、笔记、正文|原文切换。
4. **通道（channels）**：回环 HTTP 服务（127.0.0.1:43180）承载分享扩展提交（POST /capture）与 MCP 转发（POST /mcp）；全局热键 ⌘⇧C（可改 ⌘⇧V/⌥C）唤起 Spotlight 式非激活收录面板，预填前台浏览器当前页（AX 主路 + AppleScript 兜底）。
5. **远程只读（remote read，v0.2.0 新增）**：设置页开关后经 Tailscale 接口（100.64.0.0/10）监听 43181，五个只读 GET 端点（目录树/条目列表/详情/搜索/图片字节）；token 准入 + 配对二维码（{v,host,port,token}）扫码对接 Android 端；再生成 token 即吊销。
6. **MCP 面向 agent**：`Curator --mcp` stdio 转发进程 + 应用内 JSON-RPC 服务（双代际：2025-11-25 legacy / 2026-07-28 modern），10 个工具；与界面共用同一个 `WikiLibrary` 实例——agent 写完界面即刻可见，零轮询。
7. **遗留迁移**：SwiftData 旧库与三本手册日报的一次性迁移/导出（`--curator-export-wiki`），完成后旧库只读保留作冷备。

## 消费者与端
- **macOS 用户**：主应用 GUI + 分享菜单 + 全局热键。
- **AI agent**：MCP（整理自动化）。
- **Android 设备（同一主人）**：Curator Reader 只读客户端（Kotlin/Compose，`android/` 工程，debug-only 自用 sideload）——手机单栏 / pad list-detail 双栏。

条目与通道契约细节见 `api-documentation.md`；组件分工见 `component-inventory.md`。
