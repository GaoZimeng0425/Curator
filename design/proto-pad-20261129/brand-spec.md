# 品牌与资产 · Curator Reader 安卓 Pad 适配线稿

品牌是用户自己的产品 Curator Reader（安卓端），没有第三方品牌物料。

| 资产 | 取自哪里 | 怎么用 |
|---|---|---|
| 颜色令牌 | `android/app/src/main/java/dev/curator/reader/ui/theme/Theme.kt`（深色 `DarkReaderColors`） | 线稿 CSS 变量逐值照抄，没有调色 |
| 组件刻度 | `ui/common/ReaderUi.kt`（ScreenHeader / CardSurface / CapsuleSegments / Tag）、`ui/library/LibraryScreen.kt`（抽屉行、分组标题）、`ui/detail/DetailScreen.kt`（详情内容序、meta 行）、`ui/settings/SettingsScreen.kt` | 帧内 1px = 1dp，内距、圆角、字号按代码里的数 |
| 图标 | app 用的是 Material 图标；线稿用自绘的线性 SVG 近似，不用 emoji | 只表示位置与语义 |
| 条目封面 | 用户库里存的 B 站封面地址（三条已收藏视频） | 下载后压缩、base64 内嵌；仅线稿用 |
| 目录、计数、条目字段 | 此刻的库（`mcp__curator__tree` / `search` / `get`） | 原样填入，没有编造 |

form 来自内容的哪里：视觉来自 Theme.kt 与标准件代码，结构来自 herdr-chat-bridge 已拍板的 Pad 形态（`~/Documents/Learn/macos/herdr-chat-bridge/.scratch/android-pad/spec.md`、`android/.../ui/PadShell.kt`）。

没取到真实值、留了诚实占位的地方：侧栏「标签」组的计数、搜索结果卡片的标签与收录日期、来源列表里未收藏的条目（色条）。
