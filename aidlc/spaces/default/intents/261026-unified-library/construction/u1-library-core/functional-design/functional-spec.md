# 功能规格 — u1-library-core

> 行为规格：工作流与状态机的**唯一事实源**（entities/rules 不承载时序）。实现故事：US3.1（全局搜索）、US3.2（筛选）、US3.3（跨类标签）——本单元为其数据与查询层；另含薄切片演示工作流。派生视图附后。

## 工作流（源事实）

### W1 条目写入与更新（收录/迁移/编辑的落库路径，本单元视角）

1. 调用方（u2 收录编排 / u6 迁移器 / 调试入口 / 编辑入口）构造条目草稿或更新请求
2. 计算 canonicalKey（BR1.2）
3. upsert：查同 key（BR1.1）→ 命中且请求为新内容 → 走更新语义（BR1.4：显式字段覆盖、tags 并集、标识不可变）返回 updated；命中且无新内容 → 返回 existing
4. 未命中 → BR1.3 校验 → 持久化，返回 created
5. 失败（校验不过/不可变字段变更）→ 返回字段级错误，无半成品条目
6. 成功 → 单条重算该条 searchText（BR3.1）并发布快照变更

### W2 状态/收藏/笔记/已阅写入（BR2.1/BR2.2）

1. 调用方携 canonicalKey + 变更（status/favorite/note/readAt）
2. UserMark upsert（不存在则建）→ 即时持久化（变更即保存，沿 v0.1）→ 发布
3. 无条目存在时同样成立（弱挂载）

### W3 查询求值（US3.1/US3.2/US3.3 数据侧）

1. 视图传入 (分区, 搜索词, 筛选集, 排序)
2. LibraryQuery 纯函数：分区成员判定 → 搜索词子串命中 searchText → 筛选交集（type/tag/时间区间/status）→ 排序 → 返回数组（BR3.2/BR3.3）
3. 空结果 → 返回空数组（空态呈现属 u4）

### W4 薄切片演示（走廊骨架验收路径，本单元内置）

1. 应用启动 → 打开容器与快照
2. Debug 菜单「写入五类样例」→ 每类构造一条样例走 W1 落库
3. 最小画廊薄 UI：分区列表 + 简易网格读 W3 全部结果；搜索框走 W3 搜索路径
4. 点击条目 → 极简详情（title/type/tags/摘要字段）+ W2 已阅写入
5. 验证：五类各一条可见；搜索「Swift」命中技术栈样例；详情点开 readAt 已写

## 状态机（源事实）

### LibraryItem（无复杂生命周期——隐式两态）

| 状态 | 进入 | 离开 |
|---|---|---|
| 不存在 | — | W1 创建 |
| 存在（active） | W1 创建 / u6 迁移写入 | 调用方删除（保留 UserMark） |

无审核/归档态；状态维度的"生命周期"在 UserMark.status（四态枚举，无迁移约束——用户自由切换，v0.1 语义）。

### 迁移一次性状态（容器级，供 u6 消费）

| 状态 | 进入 | 离开 |
|---|---|---|
| 未迁移 | 首次安装 | u6 首启迁移开始 |
| 已迁移 | u6 校验通过 | 终态（幂等重试可重入） |

## 派生视图：实体关系图

```mermaid
erDiagram
    LibraryItem ||--o{ UserMark : "canonicalKey 弱关联"
    LibraryItem {
        string canonicalKey PK
        enum type
        string title
        string purpose
        string url
        datetime capturedAt
        list tags
        string sourceSite
        list comboItems
        text body
        string imageFileRef
        enum origin
    }
    UserMark {
        string canonicalKey PK_FK
        enum status
        bool favorite
        text note
        datetime readAt
    }
```

<!-- 文字版：LibraryItem 与 UserMark 经 canonicalKey 一对零或一弱关联；LibrarySnapshot 为内存投影不持久化。 -->

## 派生视图：规则摘要

| 规则 | 摘要（源见 rules.md） |
|---|---|
| BR1.1/BR1.4 | 判重 upsert；命中可更新（显式覆盖、tags 并集、标识不可变） |
| BR1.2 | canonicalKey 沿用 URLNormalizer；无 URL 条目用确定性合成 key |
| BR1.3 | 类型必填字段矩阵（图=url 不适用、链接类=url、技术栈=title） |
| BR1.5 | 标签全库统一命名空间 |
| BR2.1/BR2.2 | 状态弱挂载永不级联；点开即已阅（幂等） |
| BR3.1-3.3 | 逐条目 searchText（含正文）；查询纯函数；分区/筛选/排序成员判定 |

## 错误与边界（corner 扫描，本单元范围）

- 写入校验失败（BR1.3）：字段级错误返回，无半成品。
- 容器损坏/打开失败：启动期报告并引导（复用 v0.1 隐私引导卡模式），不静默重建。
- 千条量级：快照发布为增量友好的结构（避免全量重算每按键路径——搜索走预计算 searchText，BR3.1）。
- 同名不同 key（两个技术栈同名不同 URL）：独立条目（BR1.1 按 key 不按 title）。
