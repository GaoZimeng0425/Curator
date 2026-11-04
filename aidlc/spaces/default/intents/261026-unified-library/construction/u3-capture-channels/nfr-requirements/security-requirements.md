# 安全需求 — u3-capture-channels

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C3/C4）。U3 kind=library；本单元是**唯一的网络监听面**（回环入站）与图片文件写边界。子号沿用全局 NFR 编号体系（u1: 1.1/3.1/7.1/7.2；u2: 7.3/7.4；u4: 1.2/2.1/2.2/3.2/3.3/7.5/7.6；u6: 4.1-4.4/5.1/6.1）。

## 认证与授权

本地单用户应用，无用户认证/授权面。C4 的 X-Curator-Token 是**通道准入凭据**（BR3.5）：启动期 ≥128bit 随机生成、每次启动轮换、恒定时间比对、401 不区分缺失/错误（防探测）。token 不是进程级安全边界——本机同用户进程理论上可读 App Group 容器；实际边界 = 回环接口 + 本机文件权限（ADR-002 本地信任模型，entities.md ChannelDirectory 约束）。

## 数据保护与可测需求行

| ID | 需求 | 追溯 |
|---|---|---|
| NFR2.3 | **通道侧收录体感无悬挂**：服务端单请求 5s 墙钟硬预算（BR3.6，超期立即 500——取消时机语义以 nfr-design security-design 取代声明为准：无半写由 upsert 原子性承载、重试经判重收敛）+ 扩展失败即时呈现（BR3.8）——任何通道路径都不让用户面对无限等待 | NFR2、BR3.6/3.8 |
| NFR3.4 | **缩略图收录时同步生成**（BR3.2，最长边 ≤560px）——浏览零等待的渐进加载数据基础；失败回落原图（BR3.3 读取永不抛错） | NFR3、FR7.1 |
| NFR4.5 | **图片原子写零残留**（BR3.1）：store 先校验可解码 → 同卷临时文件 → rename；任何失败路径清理临时文件、目录零残留、不产生半成品条目；测试断言成功件可解码 + 失败后目录无新文件 | NFR4、AC1.4.3 |
| NFR4.6 | **缩略图不破坏原图**（BR3.2）：缩略图生成/写盘失败只影响 thumbnails/ 面，原图完整性与条目可用性不受影响（读取回落原图） | NFR4、NFR5 |
| NFR5.2 | **通道降级不阻断主应用**（BR3.4）：服务启动失败 → degraded（目录不写、通道关闭），进程内收录（面板/拖拽直调 C2）照常；ShareExtension 失败即时呈现不排队。**验证接缝（本文件口径，nfr-design/code-gen 落地为注入协议位）**：ShareSubmission 构造注入 `directoryReader: () -> ChannelDirectory?` 与 `submitter` 两接缝——测试注入端口占用强制 degraded、nil 目录、连接拒绝、超时、4xx/5xx 五路合成，断言「degraded 后进程内 C2 直调照常」与「扩展各失败路即时呈现」 | NFR5、AC5.1.2 |
| NFR6.2 | **ShareExtension 失败态最小可访问性**：失败原因用 VoiceOver 可读的静态文本控件、「打开 Curator」用系统标准按钮（全键盘可达）；不引入自绘复杂控件——可达性基线由系统分享表单与标准控件承载 | NFR6、BR3.8 |
| NFR7.7 | **出网面收敛到回环**：本单元零外部网络请求——CaptureServer 只**监听** 127.0.0.1（入站，NFR7「发起请求」不含此面）；ShareExtension 的提交是**回环目的地** POST；非回环目的地零请求；测试经注入的 endpoint 接缝断言请求仅回环 | NFR7、ADR-002 |
| NFR7.8 | **通道输入一律不可信**（BR3.6/3.10）：multipart 部件白名单 = payload（文本）+ image（二进制 ≤10MB，超限即断不落盘 413）；**未知 multipart 部件**（C4 v1 未定义）忽略并 debug 留痕、不 400（与 C4 versioning 前向兼容一致）；payload JSON **内部未知键**（body/title/favicon 等）按 BR3.10 暂存忽略不进编排；不渲染不求值任何通道内容 | NFR7、C4、BR3.10 |
| NFR7.9 | **token 通道准入控制集**（BR3.5）：启动期 ≥128bit 随机生成、每次启动轮换、恒定时间比对、401 响应对「缺失/错误」**字节级不可区分**（状态码+正文+可见头部一致——测试按行为等价断言；时序等价由 constant-time 实现约定承载，不做纳秒级断言）、channel.json 0600 落盘、退出删除 | NFR7、BR3.4/3.5 |

## 威胁考量

- **token 泄露面**：channel.json 以 0600 权限落 App Group 容器（用户级隔离）；退出即删、启动即换——泄露窗口=单次会话；配合恒定时间比对与不可区分 401（NFR7.9），把可利用面压到「本机同用户恶意进程」（超出 ADR-002 威胁模型）。
- **路径穿越**：store 只接受 bytes 不接受调用方路径；ImageFileRef 由 u3 生成（UUID+扩展名白名单），resolve 以内部映射定位——消费方无法注入 `../` 形态；suggestedExt 走**封闭白名单**（png/jpg/jpeg/gif/webp/heic/heif/tiff/bmp/avif，恰好覆盖 CGImageSource 可解码集），白名单之外一律归一为 `.bin`。
- **DoS 收敛**：监听面只收 multipart；10MB 上限 + 5s 墙钟硬预算（BR3.6）+ 回环 only——远端不可达，攻击者只能是本机进程。
- **图片解码**：ThumbnailGenerator/校验用系统解码器（AppKit/CGImageSource），不执行任何嵌入脚本；解码失败走降级（BR3.2/3.3），不崩溃不阻断。

## 合规

无外部合规约束；图片与条目数据全程不出设备（NFR7 本地性）。
