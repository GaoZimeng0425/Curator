# NFR 需求问题 — u1-library-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [架构] 数据层性能预算的验证方式？

背景：NFR1（搜索 <200ms@千条）与 NFR3（滚动 60fps）的数据侧归属本单元。查询层是纯函数，但验证需要基准。

A. 测试内基准——XCTest 里跑千条合成数据的查询计时断言（随每次本地测试自动验证，无额外工具）
B. 手动抽查——开发期用 Debug 菜单造千条数据人工体验（无自动化断言）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- 数据层性能预算（NFR1 搜索 <200ms@千条、NFR3 滚动流畅的数据侧归属）采用**测试内基准**验证：XCTest 里跑千条合成数据的查询计时断言，随每次本地测试自动验证，不引入额外工具或手动抽查。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
