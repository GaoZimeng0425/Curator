# 逻辑组件清单 — u3-capture-channels

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[安全设计 security-design](security-design.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。library 类型单元；为 Infrastructure Design 提供组件视图。

## 组件清单

| 组件 | 职责 | 故障域 | 爆炸半径 |
|---|---|---|---|
| C-1 ImageStore | C3 实现：原子写（校验→临时→rename）+ 收录时同步缩略图（CGImageSource ≤560px）+ 读取面永不抛错 + libraryLocation；同一实现符合 u2 `ImageStoring`（写面）与 u4 `ImageReading`（只读面，符合边形状适配） | 库目录文件系统 | 单次 store 失败零残留（无半成品）；读取失败降级占位（不阻断网格） |
| C-2 ChannelDirectoryStore | channel.json 生命周期：start 原子写 {port, token, pid}（0600）/ stop 删除 / 读侧现读；基路径与写入器接缝可注入（测试临时目录） | App Group 容器单文件 | 写失败 → degraded 通道关闭（主应用不受影响）；读失败 → appNotRunning 即时呈现 |
| C-3 CaptureServer | C4 实现主体：NWListener 回环绑定（requiredLocalEndpoint + portProvider 接缝）+ 鉴权中间层（常量时间比对、401 不可区分）+ 路由（/capture、/health）+ 每请求 5s TaskGroup 预算；零业务（转接 C2） | 监听与连接处理 | 单请求失败 500 不退服务；启动失败 degraded（BR3.4） |
| C-4 MultipartParser | 单遍状态机：部件白名单（payload/image）、未知部件忽略留痕、image 流式 ≤10MB 超限即断、payload JSON 反序列化 | 内存缓冲（10MB 界内） | 解析失败 → 400/413，无落盘无半成品 |
| C-5 ShareSubmission（ShareExtension 进程） | 分享项→CapturePayload 转换（BR3.9）+ 类型预览（共源 CaptureTypeInference 纯函数）+ 单次 POST（directoryReader/submitter 注入接缝）+ 失败态即时呈现（Q1=A）；零队列零缓存零重试 | 扩展进程（独立于主应用） | 失败只影响本次分享（即时提示+打开 Curator）；不拖垮主应用 |
| C-6 C3/C4 契约面 | `ImageStoring`+`ImageReading` 符合声明、CaptureServerStartResult（running/degraded）、C4 wire 形状（multipart 字段/响应码）；组合根替换 u4 `PlaceholderImageReading` | 类型边界 | 契约级；u2/u4/u5/u7 消费 |

## 隔离与共享资源

- **文件系统边界**：u3 唯一持久资源是图片库目录（C-1）与 channel.json（C-2）；条目数据零接触（全经 C1 端口，u1 容器）。目录布局（original/thumbnails）是 C-1 私有，消费方只经不透明 ref。
- **进程边界**：C-5 独立进程（ShareExtension target），与主应用唯一通信面 = channel.json（读）+ 回环 HTTP（POST）；无共享内存/无 XPC。
- **网络隔离**：C-3 只监听（NWListener），C-5 只打回环（submitter 接缝断言 host）；u3 模块零出网符号（code 期 import 审计断言，favicon/元数据出网属 u2）。
- **测试边界（对齐 T7①-⑥）**：C-1 临时目录 + 合成 PNG 直测（T7②）；C-3/C-4 回环真实起停 + URLSession 打真实请求断言响应面（T7①——超期断言为「必得 500；条目终态要么不存在要么完整（无半写）」两可语义）；C-2 基路径注入断言 0600/读回/删除/轮换（T7③）+ 端口分配器注入已占用端口×重试上限强制 degraded、进程内 C2 直调照常（T7④）；C-5 注入接缝五路合成（nil 目录/连接拒绝/超时/4xx/5xx，T7⑤）+ 失败态映射纯函数（ShareFailureReason → 文案/动作）单测（T7⑥）。

## NFR 方案落点

| ID | 方案 | 落点 |
|---|---|---|
| NFR2.3 | 通道无悬挂：5s TaskGroup 预算（超期 500、无半写由 upsert 原子性保证、重试经判重收敛）+ 扩展失败即时呈现 | C-3 / C-5 |
| NFR3.4 | 收录时同步缩略图（CGImageSource ≤560px），浏览零等待 | C-1 |
| NFR4.5/4.6 | 原子写零残留；缩略图失败不破坏原图 | C-1 |
| NFR5.2 | degraded 收敛：通道关闭不影响进程内收录；扩展 appNotRunning 即时呈现 | C-2 / C-3 / C-5 |
| NFR6.2 | 失败态系统控件 + 静态文案（映射纯函数单测） | C-5 |
| NFR7.7 | 回环绑定 + submitter 接缝回环断言；零出网符号 | C-3 / C-5 |
| NFR7.8 | 部件白名单状态机 + 未知部件/键忽略 + 10MB 流式超限 | C-4 |
| NFR7.9 | SecRandomCopyBytes 轮换 + 定长摘要常量时间比对 + 401 字节级一致 + 0600 原子写 | C-2 / C-3 |
