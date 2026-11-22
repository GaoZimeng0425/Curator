# Curator

macOS 资料库应用：浏览器扩展 / 分享菜单 / 全局热键收录，Markdown 文件树是唯一事实来源，
agent（MCP）可代为整理。本地发布流水线 `./build.sh`（门 C/D 格式静态 → 门 A 全量单测 →
archive / DMG / 安装 / 冒烟）。

## Android 只读客户端（Curator Reader）

在 Android 手机 / pad 上经 Tailscale 私网直连 Mac 上运行的 Curator，远程浏览资料库
（只读预览，无离线副本、无任何写操作）。工程在 `android/`（Kotlin + Jetpack Compose，
`:app` 单模块，applicationId `dev.curator.reader`，minSdk 26 / target 36，debug-only 自用 sideload）。

### 前置条件（两台设备）

1. Mac 与 Android 都安装并登录同一个 [Tailscale](https://tailscale.com) 账号（同一 tailnet）。
2. Mac 端 Curator 正在运行，且 Tailscale 接口存在（100.x.x.x 地址）。

### 开启远程只读（Mac 端）

系统设置风格：Curator → 设置 → 远程只读：

1. 打开「允许远程只读访问」——服务只监听 Tailscale 接口（100.64.0.0/10），不绑公网/局域网地址。
2. 页面会显示配对二维码（内含 `host + port + token`；`http://<tailnet-ip>:43181`）。
3. 「再生成」会吊销旧 token（已配对设备需重新扫码）。

### 扫码连接（Android 端）

安装 Curator Reader 后打开 → 扫 Mac 设置页的二维码 → 自动试连（GET 目录树）→ 成功即保存。
也可手动粘贴配对 JSON。Mac 睡眠/关机/不在网时显示明确错误态与重试（无缓存内容）。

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

### 功能面

- 目录树导航 / 条目列表（分页 50 条/页，滚动加载）/ 条目详情（markdown 正文 + frontmatter 元数据 + 状态四段文字）
- 多词加权搜索（Mac 端执行，权重与 Mac 内建搜索一致：标题 100 / 标签 60 / 链接 40 / 描述 30 / 正文 10）
- 封面 / 预览图（库内本地图经只读面取字节，远程封面 URL 直载）
- B 站视频条目内嵌播放；「正文 | 原文」切换（原文为隔离 WebView 直访原站）
- 手机单栏优先；pad 扩展态 list-detail 双栏
