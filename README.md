# Curator

macOS 资料库应用：浏览器扩展 / 分享菜单 / 全局热键收录，Markdown 文件树是唯一事实来源，
agent（MCP）可代为整理。本地发布流水线 `./build.sh`（门 C/D 格式静态 → 门 A Swift 全量单测
→ 门 A′/A″ extractor tsc/vitest → 门 B Android assembleDebug+单测 → archive / DMG / 安装 / 冒烟）。

## Android 客户端（Curator Reader）

在 Android 手机 / pad 上直连 Mac 上运行的 Curator：浏览资料库、分享收录、移动归位（无离线副本）。
网络走 Tailscale 还是飞连，在 Mac 的设置里选——方案照
[remotesync](../remotesync)：每台设备各选一种网，接收端按来源地址准入。工程在 `android/`
（Kotlin + Jetpack Compose，`:app` 单模块，applicationId `dev.curator.reader`，minSdk 26 / target 36，
debug-only 自用 sideload）。

### 前置条件（两台设备）

- **Tailscale**：Mac 与 Android 都安装并登录同一个 [Tailscale](https://tailscale.com) 账号（同一 tailnet）。
- **飞连**：两台设备都连上飞连；或者两台在同一个局域网里（这时直连不加密）。

### 开启远程访问（Mac 端）

系统设置风格：Curator → 设置 → 远程访问：

1. 打开「允许远程访问」——监听全部网卡，谁能连进来按**来源地址**判。
2. 「连接方式」选 Tailscale 或飞连（没选过 = Tailscale），换了立刻生效、不用重启监听：
   - Tailscale：只接受来自 Tailscale 网络的连接（`100.64.0.0/10`、`fd7a:115c:a1e0::/48`）。
   - 飞连：只接受来自私网地址的连接（`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`）——飞连分给
     设备的虚拟地址就在这些网段里，两台设备在同一个局域网里时也是。
   - 两种方式互斥：选了飞连，Tailscale 网段的来源照样被拒，反过来一样。回环两种都放行（本机自测用）。
   - 每个请求都要带 token；Curator 自己不加密，走 Tailscale / 飞连时由它们的网络负责加密。
3. 页面会显示这台 Mac 在当前网上的地址与配对二维码（内含 `host + port + token`，端口固定 43181）。
   那种网还没连上时先不出二维码，连上后设置页会自动重算（每 3 秒）。飞连每次重连都会给设备换地址，
   地址变了手机要重新扫码。
4. 「再生成」会吊销旧 token（已配对设备需重新扫码）。

### 扫码连接（Android 端）

安装 Curator Reader 后打开 → 扫 Mac 设置页的二维码 → 自动试连（GET 目录树）→ 成功即保存。
也可手动粘贴配对 JSON。Mac 睡眠/关机/不在网时显示明确错误态与重试（无缓存内容）。
手机端不设连接方式（它是纯客户端）：配对地址认 Tailscale 段与私网段两种，范围外给出
「仅允许 Tailscale 网段或私网地址」提示（明文 http 只经配对准入锁在这两种网的地址上）。
Mac 的连接方式与手机所在的网对不上时（来源被拒，403），错误态会转述 Mac 那句并提示去核对连接方式。

### 构建 debug APK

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
