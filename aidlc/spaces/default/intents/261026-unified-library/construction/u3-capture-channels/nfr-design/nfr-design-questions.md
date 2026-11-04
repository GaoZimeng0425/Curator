# NFR 设计问题 — u3-capture-channels

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

> 背景：U3 kind=library（security-design/logical-components/traceability 三件）。关键口径已在 NFR Requirements 定稿（Q1=A Network.framework 零依赖、5s 硬预算、token 控制集 NFR7.9、封闭扩展名白名单）；本阶段无新设计问题，只做汇总确认。

（本阶段无问题。）

## Consolidated Summary Confirmation

- **回环绑定**：NWListener 以 `requiredLocalEndpoint = 127.0.0.1:<randomPort>` 强制本地回环绑定（端口 0 让系统分配随机端口），绝不出现对外网卡监听（NFR7.7 落点）。
- **token 准入实现**：启动期 `SecRandomCopyBytes` ≥128bit 生成；比对用定长摘要 XOR 累加器（常量时间，~5 行自实现，零依赖）；channel.json 经 `FileManager` 原子写 + `setAttributes 0600`（NFR7.9 落点）。
- **5s 硬预算实现**：每请求独立 `Task` 包 C2 submit，与 5s 计时 TaskGroup 竞速；超期 `cancel()`——取消点天然落在 fetch（async 可取消）与 upsert（同步原子段不可入半途）之间，无半写（BR3.6 落点）。
- **缩略图实现**：`CGImageSourceCreateThumbnailAtIndex`（`kCGImageSourceThumbnailMaxPixelSize=560`）——系统级解码重绘，不手搓像素管线；失败回落原图（BR3.2 落点）。
- **multipart 解析器**：单遍状态机（boundary→part 头白名单→payload 文本/image 二进制），image 部件流式累计 ≤10MB 超限即断（NFR7.8 落点）。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
