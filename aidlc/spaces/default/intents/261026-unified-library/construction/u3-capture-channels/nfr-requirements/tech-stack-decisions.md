# 技术栈决策 — u3-capture-channels

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C3/C4）、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。零新增第三方依赖（本阶段 Q1=A 定稿）。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 本地 HTTP 服务 | **Network.framework（NWListener + NWProtocolHTTP）**（Q1=A）：Apple 原生零依赖；只绑 127.0.0.1 随机端口（BR3.4）；不触发「新增依赖属访谈级决策」 | C4、ADR-002 |
| T2 | multipart 解析 | **自写最小解析器**：部件白名单（payload 文本 / image 二进制）；未知部件忽略 + debug 留痕（前向兼容，NFR7.8）；image 10MB 上限内解析（BR3.6） | C4、NFR7.8 |
| T3 | 图片解码与缩略图 | **AppKit/CGImageSource 系统解码**：store 前校验可解码（BR3.1）；缩略图最长边 560px 重绘（BR3.2），解码失败返回 nil 回落原图 | NFR3.4、NFR5 |
| T4 | 图片库目录 | **`~/Library/Application Support/Curator/images/`**（original/ + thumbnails/ 两级）：FileManager 标准基座；BR3.1 内部布局、消费方不得假设（C3 notes）；「在访达中显示库目录」定位此根 | C3、FR7.1 |
| T5 | 通道目录 | **App Group 容器 channel.json（0600）**：主应用启动原子写 {port, token, pid}、退出删除；ShareExtension 每次唤起现读不缓存。**前提钉死**：App Group 依赖主应用与 ShareExtension 两 target 的 entitlements 声明同一 group id（macOS 上无需沙盒即可生效）——由 code-gen 在 entitlements/project.yml 落地并列入其验证步 | BR3.4、NFR7.9 |
| T6 | ShareExtension target | **NSExtension 分享目标（XcodeGen 增补 target）**：与主应用共源 CaptureTypeInference 纯函数做类型预览（target membership；仅展示，最终以服务端识别为准）；UI 沿 DESIGN v5 ExtensionPopup 视觉语言，失败态用系统标准控件（NFR6.2） | BR3.9、US1.5 |
| T7 | 验证 | **测试内基准（沿 U1/U2/U6 模式）**，覆盖安全需求全部行（NFR2.3/3.4/4.5/4.6/5.2/6.2/7.7/7.8/7.9）：① 回环真实起停 CaptureServer（随机端口+合成 token）——/capture 与 /health 全响应面（200 created/existing、401 缺失/错误**字节级一致**、400 坏 JSON、413 超 10MB、500 注入抛错路径、5s 预算以注入慢编排断言**两可语义**：必得 500、条目终态要么不存在要么完整——无半写由 upsert 原子性承载，不以取消时机断言；语义以 nfr-design security-design 取代声明为准）；② 临时目录 ImageStore + 合成 PNG——原子写零残留、缩略图回落、缺失占位、扩展名封闭白名单（png/jpg/jpeg/gif/webp/heic/heif/tiff/bmp/avif）之外归一 `.bin`；③ 目录生命周期（注入基路径到目录写入器，测试用临时目录——不依赖 test host entitlements）——0600 权限位、写后可读回、stop 后删除、重启轮换（新 token ≠ 旧 token）；④ degraded 注入（端口分配器接缝返回已占用端口×重试上限，不真占系统端口）——断言通道关闭后进程内 C2 直调照常（NFR5.2）；⑤ ShareSubmission 经 `directoryReader: () -> ChannelDirectory?` 与 `submitter: (URL, Data) async throws -> (Data, HTTPURLResponse)` 两注入接缝——URL 由 ShareSubmission 以目录结果构造、**接缝处断言 host == 127.0.0.1**（NFR7.7 回环 only 观察点）+ nil 目录/连接拒绝/超时/4xx/5xx 五路失败态即时呈现；⑥ NFR6.2 语义面——失败态映射纯函数（ShareFailureReason → 文案/动作，含「打开 Curator」动作可达）单测；零外网、零磁盘外溢（临时目录即用即清） | Q1=A 汇总确认、安全需求全表 |
| T8 | 第三方依赖 | **零新增**（Kingfisher/Pulse 为既有依赖沿用） | team 规则 |

## 验证方式

测试内全景（`ServerFixtures`/`ImageFixtures`，enum + static）：XCTest 内真实起停 NWListener（注入随机端口与合成 token），URLSession 打回环验证响应面；ImageStore 用临时目录 + 最小合法 PNG 字节断言写入/回落/占位/白名单；目录生命周期（权限、轮换、删除）与 degraded 不阻断（进程内直调）逐条断言；ShareSubmission 全失败路经注入接缝合成断言。恒定时间比对按**行为等价**断言（401 两种形态字节一致），时序性质由实现约定承载。
