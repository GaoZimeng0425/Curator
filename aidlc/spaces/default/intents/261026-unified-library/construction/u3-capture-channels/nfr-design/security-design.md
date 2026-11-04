# 安全设计 — u3-capture-channels

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C3/C4）。U3 kind=library：产安全设计与逻辑组件清单；实现机制层（口径已全部在 NFR Requirements 定稿，本文件只落实现方案）。

## 通道准入设计（NFR7.9）

- **token 生成**：启动期 `SecRandomCopyBytes` 生成 32 字节（256bit ≥ 128bit 要求），hex 编码进 `X-Curator-Token` 比对基与 channel.json；每次 start 重新生成（轮换），stop 删除目录文件。
- **常量时间比对**：两侧 token 各取 SHA-256 定长摘要 → XOR 累加器折叠比较（`diff |= a[i] ^ b[i]`）——长度差异先归一到定长摘要域，无早退分支；~5 行自实现，零依赖。
- **401 不可区分**：缺失与错误走同一响应构造函数（同状态码、同正文、同 Content-Length），字节级一致（测试断言锚点）。
- **目录文件**：`Data.write(to:options: .atomic)` + `setAttributes(.posixPermissions, 0o600)`；App Group 容器内 `channel.json`（基路径可注入——测试用临时目录，不依赖 test host entitlements）。

## 回环边界设计（NFR7.7）

- **监听绑定**：`NWParameters.tcp` + `requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: 0)`——系统分配随机端口且强制本地回环地址，内核层排除对外网卡；端口分配器接缝（`portProvider`）可注入已占用端口×重试上限强制 degraded（测试机制，不真占系统端口）。
- **出网面**：ShareSubmission 构造请求仅以 directoryReader 结果的 `127.0.0.1:<port>` 为目的地（submitter 接缝处断言 host == 127.0.0.1）；u3 主应用侧代码零 URLSession 出网符号（favicon/元数据出网属 u2 MetadataFetcher）。

## 请求处理预算与解析设计（NFR2.3/NFR7.8）

> **取代声明（沿 u2「nfr-requirements 取代 BR2.3」先例）**：本节的 5s 超期取消语义**取代** functional-design rules.md BR3.6 正文/摘要、functional-spec.md W4 与错误矩阵、security-requirements NFR2.3、tech-stack T7① 中「取消点落在 upsert 之前/超期取消无半写」的旧表述——实现与测试一律以本节为准（T7① 已同步改为两可断言）。

- **5s 硬预算（如实语义）**：每请求独立 `Task` 包 C2 submit，与 5s 墙钟计时 TaskGroup 竞速；超期 `cancel()` 并立即回 500 + Pulse 留痕（含取消原因）。**取消不保证赶在 upsert 之前**——已核对的 u2 实现把取消异常并入元数据降级路径继续完成 upsert，imageData 路径与 upsert 亦为同步段；因此「客户端收 500 但条目已完整入库」是合法终态。**无半写由 C1 upsert 原子性保证（与取消时机无关）**：单条 upsert 要么完整完成要么未发生，不存在半写条目；状态收敛出口=客户端重试（C2 find 判重命中 → 200 existing，与 FR2.5 语义一致）。不为取消时机向 u2 提增补（边缘窗口小、重试收敛，增补成本不值；留痕：若未来 u2 编排加入取消检查点可把该窗口收到零）。
- **multipart 状态机**：单遍解析（boundary 分隔 → part 头白名单 payload/image → 未知部件忽略 + debug 留痕不 400）；image 部件流式累计字节计数，>10MB **先回 413 再关连接**（定序保证客户端收到 413 呈现 serverRejected，而非断连呈现 channelUnreachable）；payload 文本字段反序列化 `CapturePayload` 失败 → 400；payload JSON 内部未知键（body/title/favicon）暂存忽略（BR3.10）。
- **不渲染不求值**：通道内容零 HTML/脚本解析面（与 u2 的字符串提取面隔离）。

## 图片写边界设计（NFR4.5/NFR4.6）

- **原子写**：`original/` 同卷临时文件（`.tmp-<uuid>`）→ `FileManager.replaceItem`（rename 语义）；任何失败路径 `removeItem` 清理临时文件（零残留测试锚点）。
- **解码校验**：store 前 `CGImageSourceCreateImageAtIndex` 试解码（不可读/损坏抛错，AC1.4.3 无半成品）；缩略图 `CGImageSourceCreateThumbnailAtIndex`（`kCGImageSourceThumbnailMaxPixelSize=560`）——系统级解码重绘，失败返回 nil 回落原图（原图完整性不受缩略图路径影响）。
- **扩展名封闭白名单**：png/jpg/jpeg/gif/webp/heic/heif/tiff/bmp/avif；白名单外归一 `.bin`（ref 不透明，消费方无法注入路径形态）。

## 降级与生命周期设计（NFR5.2/NFR3.4）

- degraded：start 失败（端口重试耗尽）→ 通道关闭、目录不写、主应用照常（进程内 C2 直调不经通道）；ShareExtension 侧表现为 appNotRunning 即时失败。
- 缩略图失败回落原图；读取面（resolve/thumbnailFileURL）永不抛错（missing → 占位，FR7.1）。

## 合规

维持 [security-requirements](../nfr-requirements/security-requirements.md) 结论：无外部合规约束，本地单机，数据不出设备。
