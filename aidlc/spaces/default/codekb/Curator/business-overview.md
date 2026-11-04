# Business Overview — Curator

## 业务域

个人生产力工具(藏品管理 / curation)。Curator(v0.1.0,`dev.curator.Curator`)是一个单人使用的 macOS 原生应用:把作者自己维护的三本「手册」日报(macOS 开源应用、安卓开源应用、Product Hunt 产品)自动汇聚成一个统一的可检索资料库,并在其上叠加个人的审阅/收藏/笔记状态。

## 数据来源(三本手册)

| 来源(`Source`) | 目录名 | 日报格式 |
|---|---|---|
| macOS | `handbook/` | 速览表 + 逐项目详情段(新旧两代格式) |
| Android | `android-handbook/` | 仅速览表 |
| Product Hunt | `producthunt-handbook/` | 速览表 + 详情段(票数/定价/链接行) |

根目录默认 `~/Documents/Learn/macos`,可在设置中改(`UserDefaults` key `libraryRootPath`)。md 文件是事实来源,应用只读、永不写。

## 核心功能

1. **解析**:日报 md → 统一条目 `ProjectEntry`(两遍式:速览表 + 详情段,字段互补贴合,兼容旧格式)
2. **归并**:同一项目跨源/跨天的多次收录按「主链接 URL + GitHub 别名 URL」归并成一个 `Project`(star 取历史最大、长文本取最近非空)
3. **画廊浏览**(DESIGN.md v4「画廊主场」):自适应卡片网格、侧栏分区(全部/最近 7 天/三源/高频标签 12/状态/收藏)、搜索(名称/标签/笔记,预计算 searchText)、三种排序
4. **收件箱审阅**:未处理项目进收件箱;「邮件契约」= 点开详情即已阅离箱;⌘1 想试 / ⌘2 已装 / ⌘3 放弃 快捷打标并自动跳下一条
5. **用户状态覆盖层**:状态(想试/已装/在用/放弃)、收藏、笔记(500ms 防抖保存),SwiftData 持久化,挂在项目规范 key 上,与 md 重扫完全解耦
6. **自动刷新**:VFS 目录监听 + 600ms 防抖全量重扫;系统隐私权限被拒时给出可操作的引导卡片

## 用户与场景

单一用户(手册作者本人)。典型循环:每晚新日报落地 → Curator 自动重扫 → 次日进收件箱逐条审阅打标 → 周末在画廊按标签/状态回查。启动自检参数 `--curator-dump-stats` / `--curator-autoquit` 支持无头冒烟。

## 关键非目标

不写手册、不同步网络、多人协作;无 REST API;头像仅只读拉取 GitHub 公开 URL。
