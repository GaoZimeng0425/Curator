# 技术栈决策 — u6-migration

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。零新增依赖。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 旧报告解析 | **复用既有 DailyReportParser**（退役封装：只调用不修改；解析语义与 v0.1 完全一致=归并结果不变的实现基础） | AC4.1.4 |
| T2 | 旧库读取 | **既有 UserStateStore 只读实例**（同 schema 打开旧库文件；不做 schema 迁移——旧库原位保留） | BR6.5 |
| T3 | 完成标记 | **UserDefaults 键 migration.completed.v1**（简单布尔标记；不进 SwiftData——避免给新库引入迁移器私表） | BR6.1 |
| T4 | key 推导 | **C1 增补入口 ItemDraftSource**（draft(url:)/draft(name:)，owner=u1；落地前注入协议位——同 U4 挂起接缝模式） | BR6.1a |
| T5 | 验证 | **测试内合成旧库**（本阶段 Q1=A）：XCTest 构造归并样本/孤儿/状态矩阵/损坏 md 全景，断言基线比对/哈希不变/幂等无重复 | NFR4、Q1=A |
| T6 | 第三方依赖 | **零新增** | — |

## 验证方式

合成旧库构造器（LegacyFixtures：enum+static）覆盖：同 URL 跨文件归并、孤儿 mark、四状态分布、损坏 md、空库；迁移断言=BaselineCounts 比对通过+md SHA-256 前后一致+重跑条目数不变。全程 inMemory/临时目录零副作用（ALWAYS 规则；md 样本临时目录构造）。
