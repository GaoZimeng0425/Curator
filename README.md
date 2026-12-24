# Curator

macOS 资料库应用：浏览器扩展 / 分享菜单 / 全局热键收录，Markdown 文件树是唯一事实来源，
agent（MCP）可代为整理。本地发布流水线 `./build.sh`（门 C/D 格式静态 → 门 A Swift 全量单测
→ 门 A′/A″ extractor tsc/vitest → 门 B Android assembleDebug+单测 → archive / DMG / 安装 / 冒烟）。

## Android 只读客户端（Curator Reader）

在 Android 手机 / pad 上经 Tailscale、飞连或局域网直连 Mac 上运行的 Curator，远程浏览资料库
（只读预览，无离线副本、无任何写操作）。工程在 `android/`（Kotlin + Jetpack Compose，
`:app` 单模块，applicationId `dev.curator.reader`，minSdk 26 / target 36，debug-only 自用 sideload）。

### 前置条件（两台设备）

1. 两台设备在同一种网里，三选一：同一个 [Tailscale](https://tailscale.com) 账号、同一个飞连这类 VPN、同一个局域网。
2. Mac 端 Curator 正在运行。

### 开启远程只读（Mac 端）

系统设置风格：Curator → 设置 → 远程只读：

1. 打开「允许远程访问」——连着哪种网就在哪种网的地址上监听（端口 43181），换了地址自动跟上，不绑公网地址。
   局域网里传的是明文，不放心的网络里请关掉。
2. 页面会显示配对二维码，内含每种网的地址和 token。
3. 「再生成」会吊销旧 token（已配对设备需重新扫码）。

### 扫码连接（Android 端）

安装 Curator Reader 后打开 → 扫 Mac 设置页的二维码 → 自动试连（GET 目录树）→ 成功即保存。
也可手动粘贴配对 JSON。Mac 睡眠/关机/不在网时显示明确错误态与重试（无缓存内容）。
配对只接受 Tailscale 网段（100.64.0.0/10）和私网 IPv4，公网地址和域名会被拒绝（明文 http 只许去私网）。
Mac 有几个地址时手机记下全部，现在这个连不上就换一个。以前配对过的手机不用重新扫码也能照常用，
但只记着 Tailscale 那一个地址；重新扫一次码，才会记下飞连和局域网的。

### 构建 debug APK

连接部分在公共库 [remote-link](https://github.com/GaoZimeng0425/remote-link)（私有）里，Mac 端和 Android 端都用它。
构建前先把它的仓库放在本仓库旁边，两个在同一个目录下。

JDK 用 Homebrew OpenJDK 17（`/usr/libexec/java_home` 找不到它，须先注入 JAVA_HOME）：

```bash
export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
cd android && ./gradlew assembleDebug
```

产物：`android/app/build/outputs/apk/debug/app-debug.apk`

安装到已连接的设备：

```bash
~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

Android 侧已并入 `./build.sh` 发布流水线（门 B：`assembleDebug` + `testDebugUnitTest`，
置于 extractor 门之后；日志留痕 `.build/gate-android.log`）——Mac 端发布时 Android
构建/单测也必须全绿。

### 功能面

- 目录树导航 / 条目列表（分页 50 条/页，滚动加载）/ 条目详情（markdown 正文 + frontmatter 元数据 + 状态四段文字）
- 浏览维度（抽屉「浏览」段）：星标入口、状态四段（想试/已装/在用/放弃）、标签列表
  （`GET /api/v1/tags` 计数降序）；过滤态在列表标题可见（如「#rust」「★ 星标」「在用」），
  标题栏 ✕ 一键清除回「全部」
- 列表打磨：按收藏时间分节吸顶（今天/昨天/本周/更早）、下拉刷新（当前目录/过滤态重拉第一页）、
  首屏 4 行骨架卡占位；详情页顶部 16:9 头图（本地 image 优先/cover 兜底，无封面不占位）
- 多词加权搜索（Mac 端执行，权重与 Mac 内建搜索一致：标题 100 / 标签 60 / 链接 40 / 描述 30 / 正文 10）
- 封面 / 预览图（库内本地图经只读面取字节，远程封面 URL 直载）
- B 站视频条目内嵌播放；「正文 | 原文」切换（原文为隔离 WebView 直访原站）
- 手机单栏优先；pad 扩展态 list-detail 双栏（左栏 320dp 保底，窄窗自动回退单栏）

## GitHub 同步（Mac 端）

资料库目录本身是一个 git 仓库，远端是 GitHub 上的私有仓库；App 调本机 `git` 拉取与推送，登录凭据
经本机 GitHub CLI（`gh`）取，自己不存 token。前置：Xcode 命令行工具（带 git）与 gh
（`brew install gh`，再 `gh auth login`）；没装 gh 时设置里只出安装提示。

1. Curator → 设置 → GitHub 同步，填仓库（`拥有者/仓库名`；目录已是某个仓库的克隆时自动填好）。
2. 新机器的空资料库点「从仓库克隆」；已有条目的资料库点「关联这个仓库」（不动资料库里的文件，随后一轮同步
   把本地改动与远端改动按文件合并）或「新建私有仓库」。
3. 之后自动同步：启动时先拉取再读库，每 30 分钟拉一次（可改），App 每次写完资料库 10 秒后提交并推送；
   也可随时点「立即同步」。

两台机器改了同一个文件的同一处时会提示冲突：资料库回到同步前的样子、什么都不丢，在终端里解决后
点一次「立即同步」。行为规格见 `design/requirements-20261105/requirements.md` §4.5。
