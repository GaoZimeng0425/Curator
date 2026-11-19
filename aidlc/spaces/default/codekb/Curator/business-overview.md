# Business Overview — Curator

> 逆向工程产物 · 2026-11-18 · commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（全量重扫，替代旧 SwiftData 架构描述）

## 业务域

Curator 是一款 **macOS 单人知识库（个人藏品库 Wiki）应用**：把「随手看到的链接 / 技术栈 / 设计图 / 文章 / 视频」统一收进一个**本地 markdown 文件树**（默认 `~/Curator/`），由人或 AI agent 逐步归位到目录结构里。核心价值主张：

- **文件即事实来源**：每条藏品是一个 `.md` 文件（YAML frontmatter + 正文），用户拥有文件的完全所有权（可用任何编辑器/Finder 直接操作）。
- **零字段一键收录**：粘贴链接/名称即收，元数据自动抓取，先落 `_inbox/` 待整理区。
- **AI 归位**：内置 MCP 服务器让外部 agent（ZCode/Claude Code 等）读库、归位、打标签；拿不准的归位以「建议」形式提交，人拍板。

## 目的与用户

- **用户**：中文为主的单用户（本机 macOS），开发者/设计师画像，收集 macOS/Android/Product Hunt 三类来源的产品与技术。
- **目的**：替代「收藏了就再也找不到」的收藏夹——收录 → 待整理 → 归位 → 检索 的闭环，全程可键盘操作。

## 关键功能（现网行为）

### 收录（四个入口，同一条编排路径）

1. **应用内快捷收录**：全局热键 ⌘⇧C（可改键）唤起 Spotlight 式玻璃面板，剪贴板 http(s) 链接自动预填；⌥↩ 连续收录。
2. **拖拽**：往主窗口拖 URL / 图片。
3. **系统分享菜单**：ShareExtension（沙盒扩展进程）经回环 HTTP 提交。
4. **浏览器扩展**（Chrome MV3，WXT）：popup 一键收录当前页（含 Readability 正文提取）、右键收录页面/图片/链接；配对码机制（host:port:token）。

所有入口最终走 `WikiCaptureService.submit`：类型启发式识别（视频域名表含 bilibili.com/b23.tv）→ canonicalKey 判重 → 元数据抓取（GitHub 仓库走 API 三连拿全名/描述/README）→ 原子写 `_inbox/`。

### 资料库浏览

- 三栏 Wiki 界面（侧栏 | 列表 | 详情），**列表/网格双模式**可切换（网格卡片带预览图）。
- 侧栏：全部 / 星标 / 待整理 / 待确认（agent 建议）+ 真实磁盘目录树 + 高频标签。
- 搜索：多词 AND · 字段加权（标题 100 / 标签 60 / 链接 40 / 描述 30 / 正文 10）。
- 详情：markdown 正文经 cmark-gfm → WKWebView 渲染（GitHub 同款还原度）；标题/描述/标签/笔记/正文可编辑（400ms 防抖落盘）；状态四段（想试/已装/在用/放弃）。
- 删除一律进系统废纸篓（可恢复）。

### MCP / agent 整理

- `Curator --mcp` 进程作为 stdio 转发端，把 JSON-RPC 转给运行中的应用（与界面共用同一 WikiLibrary 实例——agent 归位对 UI 即刻可见）。
- 10 个工具：`search` / `tree` / `list_inbox` / `get` / `create` / `update` / `move` / `propose_move` / `about` / `delete`。
- 整理手册（`about` 工具返回）：先 `list_inbox` → `get` 读全文 → 高置信 `move`、拿不准 `propose_move` → 人拍板。
- 待确认清单落 `~/Library/Application Support/Curator/pending-moves.jsonl`（应用与 MCP 转发进程共见）。

### 站点元数据与图片

- 收录时抓 og:title / og:site_name / og:description / favicon（favicon 落本地缓存）。
- 网格卡片图源优先级：本地图片 > frontmatter `cover`（agent 可写）> 页面 og:image（PreviewImageResolver 后台解析 + 7 天负缓存 + 并发封顶 4）；图片下载/缩图/缓存交 Kingfisher。

## 业务规则要点（代码在案）

- 同一 URL 重复收录不建新条目（URLNormalizer 归并协议/www/尾斜杠/.git/大小写后 SHA256 前 4 字节 = 8 位 hex id）。
- 404/410 的链接**拒收**（不落「域名壳」条目）；元数据抓取失败则降级收录（标注 degraded）。
- 资料库**只经应用修改**（2026-11-14 用户裁决）：界面/MCP/扩展都走应用内 WikiLibrary，应用不监听外部文件变更。
- 通道只绑 127.0.0.1（内核层排除对外网卡）；`/mcp` 只认主 token（扩展配对码不能借道改删资料库）。
- 密度可配（紧凑/常规）、滚动条永远留位、样式值单一来源于 Design.swift——设计治理规则写入代码注释与 DESIGN.md。

## 非 UI 消费面

- `--curator-dump-stats --curator-autoquit`：发布后冒烟自检。
- `--curator-export-wiki [--curator-wiki-root=]`：旧 SwiftData 库一次性导出到文件树（迁移收尾工具，非常驻功能）。

> 组件清单见 component-inventory.md；接口签名见 api-documentation.md；技术栈版本见 technology-stack.md。
