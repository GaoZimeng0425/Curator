# 功能规格 — u3-capture-channels

> 输入：[实体 entities](entities.md)、[规则 rules](rules.md)、[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C2/C3/C4）。本单元承接 US1.4 落盘侧、US1.5 全部（应用内「+」入口在 U4 顺带落地，此处只做 ShareExtension target 与通道）、US5.1 协议端。

## W1. 图片落盘（ImageStore.store，US1.4 / Q2=A）

1. 消费方（u2 编排 BR2.7 / u5 写路径）调 `store(bytes, suggestedExt)`。
2. 校验 bytes 可解码；不可读/损坏 → 抛错（调用方按 AC1.4.3 呈现，无半成品条目）。
3. 写同卷临时文件 → rename 进 `original/`（原子，NFR4）→ 生成不透明 ImageFileRef。
4. 内联同步生成缩略图（≤560px）写 `thumbnails/`；失败不影响 store 成功（BR3.2）。
5. 返回 ImageFileRef（原位置独立性自此成立，AC1.4.2）。

### W1 状态机（单次 store）

```
validating → writingOriginal → thumbnailing → done(ref)
validating --不可解码--> failed(抛错, 零残留)
writingOriginal --IO失败--> failed(临时文件清理后抛错)
thumbnailing --失败--> done(ref)   # 降级:读取时回落原图
```

## W2. 图片读取面（resolve/thumbnailFileURL/libraryLocation，FR7.1 / AC2.5.2）

1. `resolve(ref)`/`thumbnailFileURL(ref)`：文件在 → resolved(URL)；缩略图缺失/损坏 → 回落原图（BR3.2）；原图也缺失 → missing → 消费方占位（FR7.1），永不抛错（BR3.3）。
2. `libraryLocation()` → 库目录 URL；nil 时消费方隐藏「在访达中显示库目录」（U4 语义）。

## W3. CaptureServer 生命周期（BR3.4，US5.1 协议端）

1. 主应用启动（组合根）→ `CaptureServer.start()`。
2. 生成 ≥128bit 随机 token → 绑定 127.0.0.1 随机端口（绑定失败换端口有限重试）→ 成功：`{port, token, pid}` 原子写 App Group `channel.json`，返回 `running(目录)`；端口耗尽/启动异常：返回 `degraded(reason)`——目录不写、通道关闭、主应用不受影响（BR3.4）。
3. 服务 `/capture`（W4）与 `/health`（鉴权后 200 ok / 401 bad-token；供 u7 popup 连通性探测，ShareExtension 不用它预探测——单次 POST 即判定）。
4. 主应用退出 → 删除目录文件、关监听（stale 目录由「连接拒绝」自然暴露，BR3.8）。

### W3 状态机（服务级）

```
stopped → starting → running → stopped(退出, 删目录)
starting --端口耗尽/启动异常--> degraded(通道关闭, 目录不写; 主应用进程内收录不受影响, NFR5)
running --请求处理异常--> running(单请求 500, 服务不退)
```

## W4. POST /capture 服务端处理（BR3.5/3.6/3.7）

1. 鉴权中间层：X-Curator-Token 恒定时间比对，缺失/不符 → 401（不区分二者）。
2. multipart 解析：payload 文本字段反序列化失败 → 400；image > 10MB → 413（不落盘）。C2 之外的扩展文本字段（body/title/favicon）暂存 CaptureMultipart、按 BR3.10 忽略不报错（增补落地前），Pulse debug 留痕。
3. 构造 CapturePayload（image 部分进 imageBytes）→ **单次** C2 submit（u2 CaptureService：识别/判重/抓取/upsert 恰一次全在彼处）；每请求独立 Task、5s 墙钟硬预算（BR3.6）。
4. `created(item)` → 200 `{outcome: created, item}`；`existing(item)` → 200 `{outcome: existing, item}`；submit 抛错或预算超期取消（取消点在 upsert 前，无半写）→ 500 + Pulse 留痕（C4 增补）。

## W5. ShareExtension 提交与失败态（Q1=A，AC1.5.1 / AC5.1.2 同语义）

1. 系统分享菜单唤起扩展 → 收分享项。
2. 载荷转换（BR3.9）：URL → `.url`（suggestedType 留空）；文本 → 可解析 URL 则 `.url` 否则 `.name`；图片文件 → 读 bytes → `.imageData`；无可转换项 → invalidItem 即时失败。类型预览用共源 CaptureTypeInference 纯函数（仅展示，最终以服务端识别为准）。
3. 现读 App Group `channel.json`（每次唤起现读，不缓存）→ 目录缺失 → appNotRunning。
4. 单次 POST `/capture`（已连接则等响应上限 5s，与服务端处理上限对齐；连接拒绝毫秒级失败，含 stale 目录情形）。
5. 200 → captured：✓ 自动关（DESIGN v5 ExtensionPopup 语义）；401/400/413/500 → serverRejected(status)；超时 → channelUnreachable。
6. 任一失败态：即时显示原因 +「打开 Curator」按钮（NSWorkspace 拉起主应用，用户手动重发）——零队列、零缓存、零自动重试（BR3.8）。

### W5 状态机（单次分享）

```
received → converting → submitting → captured(✓ 自动关)
converting --无可转换项--> failed(invalidItem)
submitting --目录缺失/连接拒绝--> failed(appNotRunning + 打开Curator)
submitting --响应>5s--> failed(channelUnreachable)
submitting --4xx/5xx--> failed(serverRejected(status))
failed --用户点「打开 Curator」--> 拉起主应用后关闭扩展(不自动重发)
```

## 错误与降级矩阵

| 场景 | 行为 | 通道对方呈现 |
|---|---|---|
| store 收到不可读/损坏图片 | 抛错，零残留（W1） | u2 编排报「无半成品」错误（AC1.4.3） |
| 缩略图生成/写盘失败 | store 成功，读取回落原图（BR3.2） | 无感（NFR5 渐进不阻断） |
| 原图缺失 | missing → 占位（BR3.3） | U4/U5 占位符 + 访达定位（FR7.1） |
| token 缺失/错误 | 401，不区分缺失/错误（BR3.5） | u7 提示重新配对；ShareExtension serverRejected(401) |
| payload JSON 不可解析 | 400（BR3.6） | serverRejected(400) |
| 图片 > 10MB | 413，不落盘（BR3.6） | serverRejected(413)，提示换图 |
| C2 submit 抛错（容器/落盘） | 500 + 留痕（C4 增补） | serverRejected(500) |
| 处理超 5s 硬预算（慢抓取等） | 取消在途工作（取消点在 upsert 前，无半写）→ 500 + 留痕（BR3.6） | serverRejected(500)，用户可重试（重试大概率走降级路径成功） |
| C4 扩展字段（body/title/favicon，增补落地前） | 解析后忽略、debug 留痕，不报错不进编排（BR3.10） | 无感（200/错误语义不变）；US5.2 链路由 C2 增补落地后承接 |
| 主应用未运行（目录缺失/stale） | 即时失败 + 打开 Curator（BR3.8） | appNotRunning |
| 端口绑定耗尽/服务启动失败 | 通道关闭降级，主应用不受影响（BR3.4） | 目录缺失 → appNotRunning |
| 分享项类型不支持 | invalidItem 即时失败（BR3.9） | 不静默丢 |

## 边界与非目标

- u3 不做：元数据抓取（u2）、画廊/瀑布流展示（u4/u5）、浏览器扩展客户端与 token 配对设置流（u7 Functional Design 细化，契约 C4 已留位）、迁移（u6）。
- ShareExtension 不做网络抓取（og:meta 由服务端 C2 完成）；不做任何队列/缓存（Q1=A）。
- 通道失败永不阻断主应用进程内收录（面板/拖拽直调 C2，NFR5）。

## 契约接缝与增补落地

- **C2 additive 增补请求**（owner=u2，开放项）：body/title/faviconData 三个可选字段承接扩展正文链路（US5.2）；落地前 u3 按 BR3.10 忽略扩展字段；建议 u7 code-generation 前落地。详见 rules.md 尾节。
- **C3 增补落地**（吸收 U4 请求，见 rules.md 尾节）：ImageStore 同一实现符合 u2 `ImageStoring`（写面，store 返回 String ref）与 U4 `ImageReading`（只读面，URL? 形状；resolved(URL)↔URL、missing↔nil，符合边适配）；组合根替换 `PlaceholderImageReading`；C3 consumers += u4（只读）。
- **C4 additive 增补请求**：文档化 500（服务端处理失败/预算超期取消）与 /health 显式鉴权；见 rules.md 尾节。

## 派生视图

### 实体关系（派生自 entities.md YAML）

```
CaptureServer ──start──▶ ChannelDirectory ←──现读── ShareSubmission ──单次POST──▶ /capture
CaptureServer ──转接──▶ C2 submit(u2) ──store挂点──▶ ImageStore ──▶ ImageFileRef
ImageStore ──读取面──▶ ImageResolution ──▶ U4/U5 占位与缩略图
```

### 规则摘要（派生自 rules.md YAML）

BR3.1 原子落盘 / BR3.2 同步缩略图回落原图 / BR3.3 读取永不抛错 / BR3.4 token 启动期生成+回环+目录原子写（running|degraded 显式结果） / BR3.5 恒定时间鉴权 / BR3.6 400/413/5s 硬预算/500 边界 / BR3.7 通道零业务 / BR3.8 即时失败不排队 / BR3.9 分享载荷映射 / BR3.10 扩展字段忽略+C2 增补承接。
