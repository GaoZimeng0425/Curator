# 跨单元追溯 — build-and-test

**Verdict: PASS**（`aidlc engine sensor-traceability --stage build-and-test` → pass:true，uncovered:[]）

## 总览

| 类别 | 总数 | 覆盖 | 路径 |
|---|---|---|---|
| 功能需求 FR | 31 | 31 | 全部经用户故事 AC 链闭合 |
| 非功能需求 NFR | 7 | 7 | 全部经单元子号链闭合（NFR1.1/1.2；2.1/2.2/2.3/2.4；3.1-3.6；4.1-4.7；5.1/5.2；6.1-6.4；7.1-7.11） |
| 验收标准 AC | 52 | 52 | 全部映射到 7 个单元的真实构建文件（built_in 链） |

## 执行中的追溯修复（3 处，数据形状/登记完整性）

1. `inception/user-stories/traceability.json` 的 `"unit": null` 违反 schema（unit 存在时必须字符串）→ 删除该字段（机械修正）。
2. 单元产物散文中引用他单元子号（u4「NFR1.1/NFR3.1 属他单元」、u5「NFR3.2」、u7「NFR7.9」）被传感器误判为本单元声明 → 改写为「他单元自有铸号」措辞。
3. u4 code-generation/traceability.json 漏登自有子号 NFR2.2（提交流程反馈——实现与断言在 CapturePanelModelTests）→ 补 OK 行。

## 未覆盖元素

无（uncovered:[]）。
