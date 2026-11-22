# Deployment Log — 261122-android-viewer（零单元，express）

> 口径：本机即唯一环境（无 staging/production，无 CI/CD；2026-11-01 learned 先例沿用）。CD 配置/部署策略/环境清单三类上游工件因 deployment-pipeline 按条件跳过而缺席——按阶段文件指示改为检视工作区真实流水线（build.sh）并以其为部署路径，不触发缺失工件恢复。

## 部署路径

- **macOS**：仓库根 `./build.sh`（门 C 格式 → 门 D 静态 → 门 A 全量单测 → Release archive → 自签 → DMG → 安装 /Applications → 冒烟 → 重启正式实例）。本意图未改 build.sh；流水线在 Code Generation Step 6 完整执行并全绿（335 条测试 0 失败，冒烟 `--curator-dump-stats --curator-autoquit` 退出码 0）。
- **Android**：debug APK 交付（Q3 裁决：仅自用 sideload）。构建 `cd android && ./gradlew assembleDebug`；安装 `~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk`。安装到用户自有设备属用户动作，README 已写明全步骤（Tailscale 前置/扫码连接）。

## 部署实测记录（2026-11-22）

| 项 | 实测 | 结果 |
|---|---|---|
| 已安装 app 版本 | `/Applications/Curator.app` CFBundleShortVersionString=0.1.0，CFBundleVersion=35，安装时间 2026-11-22 16:46 | ✅ 本轮 build.sh 产物 |
| 新特性已进包 | 安装二进制内 RemoteRead 符号串 28 处（RemoteReadEngine/Connection/Models/Router/Server） | ✅ |
| 正式实例运行 | 主实例 PID 4612（16:46:07 启动，即 build.sh 重启产物）+ 既有 --mcp 转发进程若干 | ✅ |
| 冒烟（本阶段复测） | `--curator-dump-stats` 启动自检退出码 0（无 autoquit 单跑会驻留 UI，本阶段一次带 head 截断运行 exit=0） | ✅ |
| Android APK | `android/app/build/outputs/apk/debug/app-debug.apk`，25,089,451 字节，2026-11-22 16:59（build-and-test 修复测试后重新构建） | ✅ |
| 数据库迁移 | 无——文件树即数据库，本意图零 schema 变更 | N/A |

## 回滚

- macOS：退回上一提交重新 `./build.sh`（DMG keep-last 轮换在案）；资料库文件树只读面新增，无数据回滚面。
- Android：卸载 `dev.curator.reader` 即完全回退（无本地持久数据，连接配置存 DataStore）。

## 失败趟

无（本轮部署无失败趟；如实记录口径预留本节）。
