# NFR 需求问题 — u6-migration

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

> 背景：U6 kind=library（security-requirements/tech-stack-decisions/traceability 三件）。NFR4 迁移 0 丢失是本单元主责——验证方式需定。

## Q1. [可靠性] NFR4 迁移 0 丢失的验证方式？

背景：AC4.1.2 校验（数量/状态分布 100% 比对）是运行时机制；开发期如何证明「0 丢失」需要测试策略。

A. 测试内合成旧库——XCTest 构造合成旧数据（含归并样本/孤儿 mark/状态分布矩阵/损坏 md 文件），跑迁移断言 BaselineCounts 比对通过、md 哈希不变、幂等重试无重复——随本地测试自动验证
B. 手动验收——用真实旧库人工跑一次迁移核对
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **NFR4 零丢失以测试内合成旧库验证**：XCTest 构造合成旧数据（归并样本/孤儿 mark/状态分布矩阵/损坏 md），跑迁移断言基线比对通过、md 哈希不变、幂等重试无重复——随本地测试自动验证（与 U1 T5/U2 T5 的测试内基准模式一致）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
