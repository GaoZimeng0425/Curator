# NFR 需求问题 — u3-capture-channels

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

> 背景：U3 kind=library（security-requirements/tech-stack-decisions/traceability 三件）。C4 本地 HTTP 服务（回环+token）与 C3 图片原子写是本单元两条主责线；team 规则「新增依赖属访谈级决策」——本地 HTTP 服务的实现选型需要在此定。

## Q1. [本地通道] CaptureServer 的 HTTP 实现选型？

背景：C4 要在主应用内起一个 127.0.0.1 随机端口 HTTP 服务（POST /capture multipart + GET /health）；u7 浏览器扩展只能走 HTTP，故协议已定（ADR-002）。实现选型影响依赖面与工作量。

A. Network.framework（NWListener + NWProtocolHTTP）——Apple 原生，零第三方依赖；multipart 解析自写小解析器（~百行，范围受 10MB 上限保护）；符合「新增依赖属访谈级决策」的零增路线
B. 引入轻量 HTTP 服务库（如 Swifter/Hummingbird）——省自写解析，但新增第三方依赖（本次询问即完成该访谈级决策）；需随本单元进 project.yml
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **HTTP 服务走 Network.framework 零依赖路线（若 Q1=A）**：NWListener 只绑 127.0.0.1 + 启动期随机 token（BR3.4/3.5）；multipart 自写解析（10MB 上限内），不引入任何第三方依赖。
- **图片库目录**：`~/Library/Application Support/Curator/images/`（original/ + thumbnails/ 两级；BR3.1 内部布局），「在访达中显示库目录」定位此根。
- **验证方式（沿 U1/U2/U6 模式）**：测试内基准——图片原子写/缩略图回落/读取面永不抛错、服务 401/400/413/500/5s 预算、token 恒定时间比对，全部 XCTest 内可测（回环真实起停 + 临时目录），零外网依赖。
- **安全基线**：token 文件 0600 权限落 App Group 容器；本单元零出网（监听属入站回环，NFR7 的「发起请求」不含此面；ShareExtension 的 POST 是本机回环）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
