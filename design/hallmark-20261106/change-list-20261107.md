# 三栏 Wiki UI/UX 重写 · 改动清单（2026-11-07）

> 范围：`Curator/Theme/Design.swift` + `Curator/Views/Wiki/*` + `Curator/Views/SettingsView.swift`。
> 不改骨架（工具栏 + NavigationSplitView 三栏 + 状态栏）、不改数据模型与 `~/Curator` 文件布局、
> 不改快捷键语义（⌘⇧C / ⌘F / ↑↓ / ↩ / ⌘⌫ / Esc / ⌥↩）。
>
> 本清单记录的「平铺行」裁决**取代** 2026-11-05 `direction-approved.md` 第 6 条的「卡片式行」，
> 以及 `requirements.md` §5.2 里沿用的卡片措辞。

## 0. 一句话

列表去卡片化：满宽平铺行、只有 hover / 选中整行铺色；详情重排为「面包屑 → 大标题 → 动作」三层；
侧栏 44pt 行 + V2 guide 树；空态/加载/错误/浮层/设置全部走同一套 token。键盘与数据回路原样保留。

## 1. 设计令牌（`Curator/Theme/Design.swift`）

唯一来源，视图层不再出现颜色/字号/间距/圆角魔法数。

| 组 | 内容 |
|---|---|
| 密度 | `Design.Density` compact / regular：列表行高 56/80、横向 padding 16/24、纵向 8/12、行距 8/16、侧栏行高 36/44、分组间距 16/24、内容 padding 20/32 |
| 四阶冷墨 | `background #101114` → `sidebar #14151a` → `panel #17181c` → `raised #1e1f24`，另加 `raisedHover` |
| 唯一强调 | `accent #E0B34F`；`selection = accent 16%`、`hover = accent 6%`；`focus = accent` |
| 文字 | 三级：`ink / inkSecondary / inkTertiary`（对比度最低 4.79:1，见 §8） |
| 结构线 | `hairline 5.5%` / `hairlineStrong 14%` / `guide 9%`，统一 1px |
| 状态四色 | 只用于详情状态分段与 LED，不铺大面积 |
| 圆角/动效 | `Radius`、`Motion` 拆到 `Design` 扩展；动效只有 opacity / transform；骨架 1.6s 呼吸 |
| 新增 token | `badgeText`、`monogramFill`、`raisedHover`、`emptyMarkWidth/Height`、`toolbarMark*`、`detailTitleLineLimit`、toast/status/settings/capture/proposal 全部尺寸、CSS 字号/行高 |
| 按钮样式 | 主（琥珀填充，唯一 filled primary）/ 次（描边）/ 静默 / 危险 icon / 链接，全部在 `Design` 扩展 |

## 2. 列表（`WikiListView.swift`）

| 要求 | 落点 |
|---|---|
| 去卡片 | 行无 raised 底、无描边、无阴影；`ScrollView + LazyVStack` 自绘行 |
| 满宽热区 | 行 `Button` label = `grid + padding` 再 `.frame(maxWidth: .infinity)` + `.contentShape(Rectangle())`；hover 背景挂在同一 ZStack 上 |
| 行结构 | `Grid` 两行：header（星标占位 / 字母徽 / 标题+摘要 / 日期）+ meta 行 `.gridCellColumns(4)`，左右沿贴行内 padding |
| 星标独立 | 星标是覆盖在行 `Button` 上的独立 `Button`，32pt 命中区，点击不会触发行选中 |
| 行高 | regular 80 / compact 56；标题 15pt semibold 最多 2 行，摘要 1 行 |
| 选中 / hover | 选中整行琥珀 16%，hover 整行 6%；无左边条、无描边 |
| meta 行 | 目录 icon + 目录文本（待整理琥珀）/ 标签 ≤2 + `+n`，全部 mono caption 一行 |
| 键盘 | ↑↓ 由场景层 monitor 调 `moveSelection`，`ScrollViewReader` 自动把选中行滚到中心；⌘⌫ 由列表 monitor 拦截（搜索框/文本编辑中放行） |
| 状态 | 骨架屏 6 行 1:1 行高、1.6s 呼吸、reduce-motion 静态；空态分「搜索无命中 / 目录空 / 标签空 / 星标空 / 待整理空 / 空库」；解析失败深红底/描边/浅色文案 |

## 3. 侧栏（`WikiSidebarView.swift`）

- 分组标题 14pt / 600 句式标题：「资料库 / 目录 / 标签」，组间 24pt（compact 16）。
- 行高 44（compact 36）；全行可点（`.frame(maxWidth: .infinity)` + `.contentShape(Rectangle())`）。
- 计数右对齐等宽留位；0 计数灰显但保留宽度；待整理 / 待确认用琥珀胶囊角标。
- 目录树 V2：1px 竖 guide 线 + 点行折叠，无 chevron glyph；每级缩进 12pt；子行满宽。
- 解析失败行：深红底 + 深红描边 + 浅色文案，整行可点打开详情。

## 4. 详情（`WikiDetailView.swift`）

- 三层头部：① 面包屑（全部 / 待整理 / 真实目录，末段琥珀）+ 类型/日期/站点 mono；② 大标题 28pt 单行截断；③ 动作行。
- 动作层级：打开原链接（唯一 filled primary）→ 拷贝（次）→ 编辑（静默）→ 删除（危险 icon）。编辑态主按钮变为「完成」。
- 状态四段：描边 + 浅色填、无圆点、单行 `fixedSize` 不换行，可独立 toggle（再点取消）。
- 正文：WKWebView + cmark-gfm（既有架构不变），CSS 直取 Design 字号/颜色；代码块更亮、引用 1px 琥珀 guide，笔记无底色 + 1px 左线。
- 图片最大高 280、统一圆角、水平居中。
- 编辑：标题/描述/标签/笔记/正文就地编辑，400ms 防抖原子写回；切换/离开/删除前强制 flush。

## 5. 浮层 / 提示 / 状态栏 / 设置

| 文件 | 改动 |
|---|---|
| `WikiQuickCaptureView.swift` | raised 输入面 + 琥珀焦点环；按钮 40pt；错误框走 danger/error 令牌；↩ 收下、⌥↩ 连续收下、Esc 取消；剪贴板链接预填并全选 |
| `ToastCenter.swift` | 单条 toast：raised 底 + hairlineStrong 描边 + 琥珀语义图标（✓/i），错误改用 danger；圆角 8；无 `regularMaterial`；2.5s 自动消失 |
| `WikiSceneView.swift` | toast 移到右下角、`allowsHitTesting(false)`，永不遮挡顶部搜索；工具栏 mark 走 token；2s 轮询 + 窗口激活刷新不变 |
| `StatusBarView.swift` | 28pt 细栏 + 顶部发丝线；左「范围 · 共 n 条 · 选中 1」mono；右键帽提示 ⌘⇧C / ⌘F / ↑↓ / ↩ / ⌘⌫ |
| `PendingConfirmSheet.swift` | 满宽平铺建议行；采纳/否决各自独立命中；空态 + 「全部采纳」唯一主按钮 |
| `SettingsView.swift` | 自定义暗色 ScrollView 分组（外观 / 资料库 / 收录 / MCP）；密度与热键 picker；MCP 命令块按代码块样式；拷贝反馈本地化 |
| `CuratorMark.swift` | `GeometryReader` 缩放，工具栏 15×12 与空态 40×32 共用一稿 |

## 6. 键盘模型（不变）

| 键 | 行为 | 备注 |
|---|---|---|
| ⌘⇧C | 打开收录浮层 / 剪贴板预填 | 原样保留 |
| ⌘F | 聚焦搜索 | 场景层快捷键 |
| ↑↓ | 移动选中 | NSEvent local monitor，自动滚动 |
| ↩ | 打开原链接 | 场景层 monitor；文本编辑中放行 |
| ⌘⌫ | 删除选中（确认框） | 列表 monitor；搜索/编辑中放行 |
| Esc | 取消浮层 / 关闭确认 | 原样保留 |
| ⌥↩ | 连续收录 | 浮层内隐藏快捷键 |

## 7. 文档同步

- `design/requirements-20261105/requirements.md`：§5.2 补「2026-11-07 去卡片化」；§5.5 卡片措辞改「列表行」；裁决表新增一行。
- `design/ui-directions-20261105/direction-approved.md`：第 6 条卡片式行标注被 2026-11-07 平铺行取代。
- `design/hallmark-20261106/prototype.html`：仍是 11-06 旧卡片稿，未同步；以本清单与真 app 为准。

## 8. 验证结果（2026-11-07 实跑）

| 命令 | 结果 |
|---|---|
| `xcodebuild -scheme Curator build` | ✅ BUILD SUCCEEDED |
| `xcodebuild test` | ✅ 212 tests，0 failures |
| `swiftformat --lint .` | ✅ 0/96 files require formatting |
| `swiftlint lint` | ✅ exit 0，0 errors；71 warnings（67 条为仓库既有，4 条为本轮文件 `file_length`） |
| `swiftlint --strict` | ⚠️ 仍未绿：基线存量 warning 未清（本轮未新增 error；新增 warning 仅 4 条文件长度） |
| `node sloplint --scope app` | ⚠️ 未执行：环境未安装 `sloplint`（`command -v sloplint` 为空） |
| `./build.sh` | ✅ 门 C/D/A 全绿 → archive → 导出 → codesign(octok-dev) → DMG → 安装 /Applications → 冒烟自检，发布完成（0.1.0 build 12） |

对比度抽查（正文/面板/raised/sidebar 四底最差值）：`inkTertiary` 4.79:1、`danger` 4.95:1、`statusAbandoned` 5.71:1，均 ≥ 4.5:1；`accentInk` on `accent` 9.27:1。

## 9. 手动验收清单（未自动化）

1. 列表选中整行铺色、hover 整行微亮，点击行内任何空白都选中。
2. 点星不改变选中；星标后侧栏「星标」计数变化。
3. 搜索无结果 → 「清除搜索与目录筛选」→ 回到全部（本机实测 918 条）。
4. ⌘⌫ 弹确认；编辑正文时 ⌘⌫ 只删文本。
5. ⌥↩ 连续收录：浮层不关、输入清空、toast 逐条出现。
6. 正文编辑 400ms 后落盘；外部改文件 2s 内刷新。
7. toast 只在右下角，不挡搜索框。
8. 三栏之间发丝线常显；状态栏常显且计数随选择变化。
