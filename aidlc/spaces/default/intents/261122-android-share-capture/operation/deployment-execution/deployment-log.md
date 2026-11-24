# Deployment Log — 261122-android-share-capture（含增补批次）

> 口径：本机即唯一环境（先例沿用）。部署路径 = build.sh 流水线（macOS）+ debug APK sideload（Android）。

## 部署实测记录（2026-11-23）

| 项 | 实测 | 结果 |
|---|---|---|
| macOS 安装 | `/Applications/Curator.app` 0.2.0 (build 39)，2026-11-23 01:14 安装（本轮 build.sh 第 3 趟产物） | ✅ |
| 正式实例 | PID 46963 运行中（流水线重启产物） | ✅ |
| 新写面进包 | 二进制 RemoteRead 符号 28 处（含 capture/move 路由扩展） | ✅ |
| 发布流水线含新门 B | 门 B Android 首跑全绿（assembleDebug + 34 单测） | ✅ |
| 冒烟 | build.sh 内置 `--curator-dump-stats --curator-autoquit` exit 0 | ✅ |
| Android APK | `android/app/build/outputs/apk/debug/app-debug.apk` 25,089,451 字节（2026-11-23 01:08） | ✅ 产出 |
| APK 装机 | **设备未连接**（adb devices 空）——待用户插上手机后安装 | ⏳ 挂起 |

## 失败趟（如实）

本轮 build.sh 共 3 趟：第 1/2 趟撞构建库锁（钩子停摆期中断构建的活进程残留，pkill + 清 stale 产物后第 3 趟全绿）；无代码层失败。

## 回滚

- macOS：退回上一提交重跑 build.sh；写面为纯新增（回环/读面零改动），数据面零迁移零回滚面。
- Android：卸载重装 APK；分享/移动均无本地持久态（DataStore 连接配置不变）。

## 遗留

- APK 待装机（设备连接后 `adb install -r android/app/build/outputs/apk/debug/app-debug.apk`）。
- CodeKB api-documentation.md 未含 tags 端点/过滤参数增补（RE 产物，留下一意图重扫时入档）。
