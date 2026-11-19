# 可行性澄清问卷 — bilibili-capture

> 本阶段问题均为技术/流程向,按用户 2026-11-18 授权(产品实质问亲问、技术流程代答)由架构师按调研结论作答。无产品级新问题。

## Q1. [架构] 要与哪些既有系统集成?

- A. B 站公开 web API(元数据)+ 既有收录管线三入口(快捷面板/HTTP 通道/MCP)+ frontmatter 文件存储 + Kingfisher 图片缓存
- B. 还有其它外部系统
- X. Other (please specify)

[Answer]: A(代答:管线调研 2026-11-18 全链路核实,三入口收敛于 WikiCaptureService.submit)

## Q2. [架构] 合规/监管要求?

- A. 无监管要求;B 站服务条款口径=仅取公开元数据 + 官方嵌入播放器,不涉及破解/账号自动化,低风险
- B. 有合规要求
- X. Other (please specify)

[Answer]: A(代答:单人本地应用;对照用户指定的 BiliSail 参考仓库,本项目不碰登录/弹幕/下载,风险面更小)

## Q3. [架构] 技术栈与技能画像?

- A. Swift 6 / SwiftUI / AppKit;WKWebView 已在正文渲染使用;Kingfisher 8.x 唯一第三方依赖;单人 + AI 协作
- X. Other (please specify)

[Answer]: A(代答:仓库现状 + team.md Code Style)

## Q4. [架构] 预算与时间约束?

- A. 无预算约束(本地开发);节奏=单人业余,范围已由意图边界(Q7/Q8)锁定
- X. Other (please specify)

[Answer]: A(代答)

## Q5. [架构] 组织阻碍?

- A. 无(单人项目,无变更冻结/竞争优先级)
- X. Other (please specify)

[Answer]: A(代答)

## Q6. [架构] AWS/云服务在用情况?

- A. 不适用——本机即唯一环境(沿 unified-library 意图先例,AWS 模板问题映射为不适用项)
- X. Other (please specify)

[Answer]: A(代答:project.md Corrections 既有先例)
