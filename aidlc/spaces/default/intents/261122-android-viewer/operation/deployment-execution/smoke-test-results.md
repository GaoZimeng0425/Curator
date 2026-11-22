# Smoke Test Results — 261122-android-viewer

> 冒烟口径：build.sh 内建冒烟（`--curator-dump-stats --curator-autoquit`，退出码 0 为过）+ 本阶段复测。自动化冒烟只验 macOS 侧；Android 端与只读链路的界面效果按仓库纪律由用户在检查点眼验（XCUI 永不主动）。

## 已执行冒烟

| 冒烟项 | 时刻 | 命令/方法 | 结果 |
|---|---|---|---|
| macOS 发布冒烟（安装后自动） | 2026-11-22 16:46（build.sh 流水线内） | `--curator-dump-stats --curator-autoquit` | ✅ 退出码 0 |
| macOS 冒烟复测 | 2026-11-22 17:36（本阶段） | `/Applications/Curator.app/Contents/MacOS/Curator --curator-dump-stats`（启动自检路径） | ✅ exit=0（应用正常启动、资料库加载无致命错；NSTableView setRowHeight 噪音为既有既有噪音，非本意图引入） |
| 新服务面进包验证 | 2026-11-22 17:36 | 安装二进制 strings 检索 RemoteRead 符号（28 处命中） | ✅ |

## 待用户眼验清单（真机 + Tailscale，非自动化）

1. Mac 设置页「远程只读」：开关打开 → 显示 tailnet 地址与 QR；未装 Tailscale 时的提示文案。
2. Android 安装 APK → 扫码 → 试连成功进入资料库。
3. 目录树导航 → 分页列表（封面图显示）→ 详情页（markdown 正文 + 元数据 + 状态四段文字）。
4. 搜索：多词加权，结果排序对齐 Mac 端。
5. B 站视频条目：内嵌播放（BV 形态；av 形态回退「在 B 站打开」外链）。
6. 「正文 | 原文」切换：隔离 WebView 加载原 URL。
7. pad 设备：双栏 list-detail 布局；手机：单栏 + 树抽屉。
8. 错误态：Mac 退出/断开 Tailscale 后 Android 显示明确错误屏 + 重试 + 改配置入口。

## 结果判定

自动化冒烟全过；眼验清单待用户执行（Deployment Execution 关口后用户自行验收，属使用验收不属部署验收）。
