# 功能设计问题 — u1-library-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [架构] 全局搜索要不要命中文章正文？

背景：契约遗留的开放问题——searchText 预计算的命中字段集。名称/用途/标签/URL 已确定入索引；唯一悬而未决的是文章正文（经扩展收录，可能每篇数千字）。

A. 入索引——文章正文可被搜索命中（千条量级下索引体积仍可控，找得到的价值最大化）
B. 不入索引——正文只在详情可读，搜索不命中（索引更小更快，实现更简单）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：入索引——文章正文可被搜索命中）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
