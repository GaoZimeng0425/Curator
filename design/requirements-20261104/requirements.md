# Curator 产品需求定稿 v1(2026-11-04)

> **已作废(2026-11-05)——被 `design/requirements-20261105/requirements.md`(v7)取代;frontmatter 规范/导出映射/MCP 8 工具/验收项已被 v7 吸收;「方向整体改写」中砍掉体验轴的部分被 v7 推翻;原文保留作追溯。**

> 取代 DESIGN.md v6(「管制台」)与裸骨架决议——方向整体改写。
> 依据:`requirements-gap-draft.md`(体感调查)+ 2026-11-04 两轮裁决访谈。
> 一句话:**Curator 是个人藏品的 LLM-Wiki——一键收进 markdown 文件树,外部 agent 经 MCP 精准查询与整理;应用内不内置 AI。**

## 1. 产品定位

- 一个人用的 macOS 原生应用。收藏 GitHub 项目 / 文章 / 视频 / 设计图 / 技术栈,打标签、星标、记笔记。
- 收藏的**事实来源是本地 markdown 文件树**(目录可分层,由 agent 建),应用是它的浏览/编辑壳。
- 整理与提问由**外部 agent**(Claude Code 等,经 MCP)完成。应用不调 LLM、不内置问答。
- 「看不出来收集的东西都是干嘛的 / 不知道怎么用」→ 产品修法:**阅览层收敛为目录树 + Markdown 预览**,一切围绕「这个条目是什么、在哪、怎么用」组织。

## 2. 核心闭环(唯一优先级)

```
一键收下(零字段) → 落 _inbox(未分类) → 你喊 agent「整理未分类」
→ agent 经 MCP 逐条读/归位 → 目录树里精准找得到 → ↩ 打开原链接
```

应用内一切功能都服务这条链;链外的(状态打标、分期、批量操作等)全部砍掉。

## 3. 存储:Markdown 文件树(事实来源)

### 3.1 布局

```
~/Curator/            ← 资料库根(设置可改)
├── _inbox/                     ← 所有新收录落这里(未分类);agent 移走即归档
├── images/<id>.<ext>           ← 设计图等图片,拍平存放
└── <主题>/<子主题>/<slug>-<id>.md   ← 分层全交给 agent,应用永不自动建层
```

- **每条一个 `.md`**;文件名 `<slug>-<id>.md`(slug 截 40 字符,非法字符去掉;id 8 位)。
- **`id` = SHA-256(canonicalKey) 前 8 hex**;canonicalKey 沿用现有 `URLNormalizer.key`(精确去重/判重语义不变)。id 与路径无关 → agent `move` 不断链。
- **frontmatter 是元数据唯一载体**(YAML):
  ```yaml
  ---
  id: a1b2c3d4
  title: Ghostty
  url: https://github.com/ghostty-org/ghostty
  site: github.com
  type: product            # product|techStack|designImage|article|videoLink(存量保留,不扩展)
  tags: [terminal, swift]
  starred: false
  created: 2026-11-04T07:20:11Z
  source: extension        # manual|extension|share|migration
  description: 一句话(可空,og:description 预填)
  combo: [swift, gpu]      # 仅 techStack(存量),数组
  note: |                  # 多行笔记,YAML literal block
    自己的备注
  ---
  <正文 markdown(原始正文,扩展/迁移带进来的)>
  ```
- 应用启动**全量扫描**建内存索引(≤1 万个文件,秒级);**FSEvents 监听**文件树,agent 的外部改动 500ms 防抖后增量重扫。内存索引即唯一检索面,**不维护第二份 SQLite**(双轨一致性不做)。
- 所有写(新建/编辑/删除/归位)走**原子写**(tmp + rename);删 = 移入系统废纸篓(可逆)。

### 3.2 存量导出(一次性)

766+ 条 SwiftData 条目 → 导出到 `<root>/_inbox/`(扁平):

| SwiftData | → md | 说明 |
|---|---|---|
| LibraryItem.canonicalKey | id / 判重 | 不变 |
| title / purpose / url / sourceSite | title / description / url / site | purpose→description |
| tags / capturedAt / origin | tags / created / source | origin=report→`migration` |
| body | 正文 | 原样保留 |
| comboItems | combo | 仅 techStack |
| imageFileRef | images/<id>.<ext> | 拷贝图片文件 |
| UserMark.favorite / note | starred / note | **status、readAt 丢弃**(状态打标砍掉) |

- 导出后核对:数量一致(条目数、图片数)、随机抽查 10 条正文完好。
- 导出落地、应用以文件树跑通后,**删除** SwiftData 容器与 ItemStore(备份=文件树本身 + 原 sqlite 不动留作冷备)。
- 归位:用户对 agent 说「整理未分类」,agent 逐条 `get` → 决定目录 → `move`。应用不做任何自动分类。

## 4. 收录:一键、零字段

| 入口 | 行为 |
|---|---|
| 浏览器扩展(点图标 / 右键页·图·链) | 一键收下,带 title+正文+favicon+og,无面板 |
| 复制 URL 后 ⌘⇧C(热键) | 剪贴板有 http(s) → **直接收下,零字段**;无 URL → 弹最小浮层(单输入框:粘贴 URL 或名称) |
| 系统分享菜单(Share Extension) | 一键收下(保持现状) |
| 拖 URL / 图片到主窗口 | 收下(保持现状) |
| ＋收录按钮 | 同 ⌘⇧C |

- **不再有 460pt 收录面板**(类型识别预填/标签字段/备注字段全部退役;类型推断保留在后台自动完成)。
- **og:description 预填**:任何带 URL 的收录,元数据抓取追加 `og:description` → description(手录条目也有描述)。抓取失败不阻塞收录。
- 收录成功 = 不打断:窗口不抢前台到新面板,toast 式轻提示「已收下 → 未分类 n」,不自动打开详情。
- 判重沿用 canonicalKey:同 URL 重复收录 → 提示「已在库:《x》」,不新建。

## 5. 阅览:三栏 Wiki(主界面唯一形态)

```
┌─ 侧栏 ──────┬─ 条目列表 ────────┬─ Markdown 预览 ──────────┐
│ ★ 星标      │ 标题  ★  11-04    │ 渲染预览(默认)           │
│ 待整理 12   │ 标题     11-02    │ ───────── 编辑切换 ────── │
│ ─────────── │ …                │ 就地编辑:标题/描述/标签/  │
│ 目录树      │ (按目录或时间     │ 星标/笔记/正文            │
│  开发/      │  分组,可 ↑↓ 导航) │ 自动保存(失焦/500ms)     │
│    swift/   │                  │ ↩ 打开原链接 · ⌫ 删除     │
│  设计/      │                  │                           │
│ 标签(高频)  │                  │                           │
└─────────────┴──────────────────┴───────────────────────────┘
```

- **侧栏**:`★ 星标` / `待整理 n`(开篇即见未分类缺口) / **目录树**(磁盘真实层级,展开/折叠,选中即过滤) / 高频标签(点 = 过滤)。不再有资料库五分区、KINDS 分组。
- **列表**:标题 + ★ + capturedAt(月-日);按「未分类/星标/目录」上下文显示;搜索(⌘F)实时过滤(标题+正文+tags)。
- **预览**:Markdown 渲染;设计图条目在顶部显示本地图片。描述/标签/笔记区块直接内联编辑,**失焦即写回 md**。
- **删除**:⌫ 或右键 → 确认 → 移入废纸篓。
- **打开**:↩ 或双击 → NSWorkspace.open。
- 退役:卡片网格、瀑布流、Mail 三栏、详情浮窗/右栏双形态、状态四段、状态栏、仪表读出行、六种排序菜单、类型/状态筛选菜单。

## 6. MCP server(给 agent 的查询/整理接口)

形态:`Curator --mcp`(stdio,JSON-RPC 手写实现,**零新增依赖**)。Claude Code 注册:

```
claude mcp add curator -- /Applications/Curator.app/Contents/MacOS/Curator --mcp
```

设置页底部显示这条可复制命令。工具(V1,最小集):

| 工具 | 说明 |
|---|---|
| `search(query, limit=20)` | 全文+标签匹配,返回 markdown 列表(id/path/title/一行摘要) |
| `tree()` | 返回目录树(相对路径+每目录条目数) |
| `list_inbox()` | 未分类条目列表(id/title/url) |
| `get(id)` | 完整条目 markdown |
| `create(url?, title?, tags?, description?, body?)` | 一键收下(url 判重;落 _inbox) |
| `update(id, {title?, description?, tags?, starred?, note?, url?})` | 补丁式更新,整表替换 tags |
| `move(id, dest_dir)` | 归位:移动 md 到 dest_dir(目录不存在则创建——**唯一允许建目录的入口**) |
| `delete(id)` | 移入废纸篓 |

返回一律 markdown(代码块/表格),不返回 JSON blob。错误:`not_found` / `invalid_id` / `io_error`,消息可读。
并发:stdio 单请求顺序处理;写保持原子写纪律。

## 7. 设置(精简为两类)

- **资料库目录**(默认 `~/Curator`;改动后重扫)
- **全局热键**(默认 ⌘⇧C,预设三档;热键回调=activate+唤起)
- 浏览器扩展配对维持现状(扩展需要 token);「报告归档」「迁移状态」等 UI 删除。
- MCP 注册命令可复制(§6)。

## 8. 明确砍掉(2026-11-04 裁决)

状态四段(想试/已装/在用/放弃)及 triage 快捷键 · 收件箱 · 卡片/瀑布视图 · AI 日报导入通道与迁移代码(MigrationRunner/Legacy*/DailyReportParser) · SwiftData 存储 · 460pt 收录面板 · 排序/筛选菜单 · 自定义视觉工程(Design.swift 不复活,系统控件为底,把层次留给字号/字重/间距) · 云同步/备份(文件树可自行 rsync/git,不另做) · 内置 AI · 批量操作 · 大图浮层 · 仪表读出行 · 调试菜单 · 公证分发。

## 9. 技术与测试契约

- 存储层重写为纯 Foundation(`LibraryItem` struct + `FrontmatterCodec` + `FileStore`(scan/watch/atomic write/trash));SwiftData 全退役。
- 查询层保留纯函数思想:`UnifiedQuery` 精简为 搜索/星标/目录/标签 四谓词。
- 测试:**删除**钉旧契约(迁移/收件箱/状态打标/parser)的用例——属契约升级(人门批准),非削弱;**新增** FileStore/FrontmatterCodec/导出完整性/MCP 工具契约用例;UI 行为测试改为三栏 Wiki 最小集。
- 构建:project.yml 唯一事实源,xcodegen 重生成;build.sh 全门照跑;永不直改 pbxproj。
- NEVER 保持:md 原子写不留半截 · canonicalKey 归一化语义 · 测试不写真实用户目录(导出测试用 fixture 根)。

## 10. 验收标准(签收)

1. 扩展/热键/分享/拖拽 一键收下,全程无字段填写;重复 URL →「已在库」。
2. 收录后 toast 轻提示,窗口不跳变;`_inbox` 计数 +1。
3. 766 条全部导出可读:数量与 sqlite 一致,抽查 10 条正文/标签/星标/笔记完好;图片文件齐。
4. 三栏 Wiki:目录树展开/选择过滤正确;搜索实时;↩ 打开;⌫ 删除入废纸篓;就地编辑失焦写回。
5. `claude mcp add curator …` 后,agent 可 search/get/move/update/create;app 内实时看到 agent 的归位结果(watch 生效)。
6. 全量测试绿(新契约);`./build.sh` 发布门绿;手测清单过。
7. 「整理未分类」实测一轮:agent 归位 ≥50 条后 app 无需重启。

## 11. 实施顺序(建议,每步可独立验证)

1. **P1 存储重写 + 导出**:LibraryItem(struct)→ FrontmatterCodec → FileStore → `--curator-export` 一次性导出 + 计数核对(此步之前不动 UI;766 条先落盘为准)。
2. **P2 阅览重写**:Wiki 三栏(侧栏目录树/星标/待整理/高频标签 + 列表 + MD 预览/编辑),删除旧 Gallery 视图与卡片/瀑布。
3. **P3 收录打磨**:⌘⇧C/扩展/分享/拖拽全走零字段路径;og:description;toast 提示;收录面板退役;最小浮层兜底。
4. **P4 MCP**:`--mcp` stdio 子命令,8 工具,Claude Code 实挂验证。
5. **P5 清理**:删 legacy(迁移/SwiftData/旧测试/Settings 旧节)、project.yml 再生、DESIGN.md 重写为 v7(指向本文件)、全门绿。

每阶段结束停一下给你看(G5 式体感验收),不一次闷头写完。
