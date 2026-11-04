# 安全设计 — u7-browser-extension

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C4）。u7 的安全设计=扩展侧消费面 + Swift 侧顺带三项（pairToken/SettingsView/C2 增补）的技术设计。

## pairToken 双凭据（NFR7.11，Q1=B）

- **生成与存储**：主应用首次启动检测 pair.json 缺失→SecRandomCopyBytes 32B 生成→0600 原子写（channel.json 同目录同模式，ChannelDirectoryStore 同模式复刻）；「重置配对」= 重新生成+原子替换（旧值立即失效——比对只读当前文件；与 NFR7.11「删除 pair.json」表述等价：原子替换即旧值即刻不可用，fd W1「轮换」取此语义）。**Swift 侧日志卫生**：Pulse 留痕与任何错误文案不包含 pairToken 明文（只记事件类别）。
- **服务端接入**：CaptureServer 鉴权函数扩展为双凭据（主 token ∥ pairToken 各自恒定时间比对，任一命中即过；401 同构语义不变——错误/缺失任一凭据字节级一致）。
- **展示与复制**：SettingsView 配对区显示 `127.0.0.1:{port}` + 配对码，一键复制拼 `host:port:pairToken` 单串（NSPasteboard，用户主动行为）；重置需确认弹层（防误触）。
- **扩展侧存储**：chrome.storage.local（浏览器 profile 内，同用户隔离）；不进 console.log/不随日志外发。

## 网络面收敛（NFR7.10）

- captureClient/pairing 为唯一 fetch 出口，目的地白名单 `http://127.0.0.1:{port}`（vitest 代码层断言：mock fetch 校验 URL.host === '127.0.0.1'，任何其他 host 的调用使测试红）。**豁免白名单机制**：断言带显式豁免清单常量（唯一条目=favicon 抓取转 data:），豁免外的 fetch 全部必须回环——豁免项增删改即测试红。
- favicon 展示：chrome.tabs favIconUrl 转 **data: URL** 再入 `<img>`（fetch 转 base64，属 127.0.0.1 之外的唯一豁免条目且经 data: 形态隔离原始 origin）；转换失败不显示图标（TypeBadge 色条兜底）。
- manifest host 权限仅 `http://127.0.0.1:*`；无 `<all_urls>`、无 cookies/webRequest 权限。

## 不可信输入防线（沿 u3 口径）

- 提取的正文/标题/favicon 作为不可信数据进 multipart payload——服务端 u3 三层不可信（部件白名单/未知键暂存/不求值）承接；扩展 popup 只以 textContent 显示标题（无 innerHTML、不渲染正文）。
- C2 增补（Q2=A）：CaptureService 接收可选 body/title/favicon 进 ItemDraft——body 进文章条目正文字段（SwiftUI Text 渲染无 HTML 求值，沿 u4 呈现安全口径）。

## 可访问性（NFR6.4）

popupState 每态携带 ariaLive 文案 key（vitest 断言映射完整）；popup/options 原生 button/input 带 label；真机键盘走查入体感清单。

## 验证设计

- 自动层：vitest 目的地断言/pairing 解析容错/popupState ariaLive 映射；Swift 侧 CaptureServerTests 扩展——pairToken 200/401 字节级一致/重置后旧值 401/pair.json 0600；CaptureServiceTests 扩展——body/title/favicon 进条目回读断言（C2 增补）。
- 体感层：真机配对→收录→重置配对→旧串失效人验。
