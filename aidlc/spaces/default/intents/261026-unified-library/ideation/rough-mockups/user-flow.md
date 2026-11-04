# 用户流程 — Curator 统一资料库

> 输入：[意图声明](../intent-capture/intent-statement.md)、[范围文档](../scope-definition/scope-document.md)、[线框图](wireframes.md)。成功标准对齐意图声明：随收随得（分钟级收录、之后找得到）。

## Flow 1：快速收录（核心流程，三入口汇聚）

```
[global hotkey]      [drag to window/dock]   [share menu / + button]
      |                     |                        |
      v                     v                        v
  Capture panel(W4)   straight to Inbox      Capture panel(W4)
      |                     |                        |
      +----------+----------+                        |
                 v                                   |
        type auto-guessed ---------------------------+
                 |
        [user adjusts type/note/tags] (optional)
                 |
                 v
             Capture --> Inbox (Review)
                 |
                 v
      item visible in its type section (W1/W2/W3)
```

- Persona：项目所有者（唯一用户）
- Trigger：任何应用里遇到想收的素材（产品链接/技术栈想法/设计图/文章/视频链接）
- Steps：
  1. 任意位置 → 按全局快捷键（或拖拽/分享菜单）→ 收录面板弹出，焦点在输入框
  2. 粘贴 URL / 拖入图片 / 输入名称 → 系统自动识别类型（可改）
  3. （可选）填备注、加标签 → Enter 收录
  4. 面板消失，素材进入收件箱；对应类型分区立即可见
- Success outcome：≤1 分钟完成一次收录；不打断当前工作
- Error paths：
  - 链接抓取失败（无网络/站点拒绝）→ 先收为裸链接条目，内联提示「元数据稍后补抓」，不阻塞收录
  - 图片文件不可读 → 面板内错误提示 + 保留已输入内容
  - 重复收录同一 URL → 识别为同一条目，提示已存在并跳转

## Flow 2：找回（检索/浏览）

- Persona：项目所有者
- Trigger：做新项目/找参考时打开 Curator
- Steps：
  1. ⌘F → 全局搜索（跨五类：名称/一句话/标签/URL）
  2. 或侧栏直入类型分区（产品/技术栈/设计图/文章/视频）浏览
  3. 筛选（类型/标签/时间/状态）缩小范围 → 点击卡片 → 详情浮层（产品/文章/视频：既有浮层；设计图：大图浮层 W5；技术栈：组合清单 W3）
  4. Esc 回到画廊继续
- Success outcome：1 分钟内定位到既有素材
- Error paths：
  - 无结果 → 空态提示调整筛选词，给出「清除全部筛选」快捷动作
  - 图片文件丢失（库目录被外部改动）→ 占位符 + 「在访达中显示库目录」

## Flow 3：收件箱审阅（既有流程扩展至五类，Should 级）

- Persona：项目所有者
- Trigger：打开「审阅 > 收件箱」
- Steps：
  1. 队列列出待审条目（含新收录的五类）→ 详情并排
  2. ⌘1-4 打标（想试/已装/在用→适用性差的类型可「忽略」）→ 自动跳下一条
- Success outcome：收件箱清空，条目落入对应状态视图
- Error paths：单条损坏不阻塞队列其余条目（跳过并标记）

## Flow 4：迁移（一次性，发布前必须完成）

- Trigger：首次启动新版本
- Steps：检测旧数据（报告文件+状态）→ 迁移进度 → 校验（数量/状态分布比对）→ 报告结果
- Success outcome：旧收藏全部出现在产品分区，状态/标签保留
- Error paths：校验不一致 → 列出差异清单 + 「重试迁移」；原数据永不删除

## Assumptions & Open Questions

- [assumption] Flow 1 的元数据自动抓取（产品/文章标题等）范围与失败降级策略，留给需求阶段定细节。
- [assumption] 视频链接条目详情 = 标题/来源/链接/笔记（无内嵌播放），与文章同构。
