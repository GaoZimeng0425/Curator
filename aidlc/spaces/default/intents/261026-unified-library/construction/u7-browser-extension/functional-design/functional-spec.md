# 功能规格 — u7-browser-extension（自包含交互规格）

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)（U7：wxt MV3 popup+正文抓取+提交协议+配对流；独立 npm 构建 `extension/`）、[故事 stories](../../../inception/user-stories/stories.md) US5.1/US5.2（AC5.1.1/5.1.2/5.2.1/5.2.2）、[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR3.1/FR3.2/FR1.5）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C4 本地 HTTP、C2 submit 增补）、DESIGN.md v5 ExtensionPopup。UI 单元：本文件自包含（无 entities/rules 工件）。

## 画面与结构

ExtensionPopup（320×140：页面标题+favicon+识别类型+Capture 按钮；成功 ✓ 自动关；失败显示未运行态+「打开 Curator」）；Options 配对页（粘贴 host:port+pairToken 一次）；右键菜单（页面/图片/链接三入口）。

## W1. 配对流程（Q1=B，C4 开放问题收口）

1. 主应用设置页新增「扩展配对」区：显示 `host:port` 与**配对码**（pairToken 表现形态）+「一键复制」+「重置配对」按钮（重置需确认弹层）。**实现归属=u7 Bolt 顺带 Swift 侧小改**（SettingsView 增配对区，比照 u3/u2 顺带先例；u7 不只动 extension/）。
2. pairToken 生命周期独立：首配对时 SecRandomCopyBytes 生成一次、0600 落盘（channel.json 同目录 pair.json）；用户「重置配对」才轮换；主 token 每次启动轮换不变（NFR7.9 additive 补记）。
3. 扩展 Options 页粘贴配对串（`host:port:pairToken` 单串或分字段）；校验方式=**GET /health** 携 `X-Curator-Token: pairToken`（与 C4 契约动词一致）→ 200 即配对成功（401 则串无效）。
4. 配对态存 chrome.storage.local；未配对时点扩展按钮 → 弹「未配对，去 Options」引导。
5. **popup 打开即预探**：GET /health（C4 文档化用法）——200 正常 / 401 配对失效（引导重配）/ 请求失败=Curator 未运行（「未运行」态不等提交超时即呈现）。

## W2. 一键收录（AC5.1.1 / FR3.1）

1. 点扩展按钮 → popup 展示当前页标题+favicon+识别类型（URL 规则 TS 复刻 u2 CaptureTypeInference 的域名/模式表——**纯展示，不作为 suggestedType 发送**；类型判定权威在服务端 infer 自主）→ Capture。
2. 提交：POST /capture（multipart：payload JSON + 可选 image），X-Curator-Token=pairToken；**2s 超时**（C4 M5 明文口径，短于服务端 5s 硬预算——客户端先失败先呈现，不与服务端竞速）；200（created/existing）→ ✓ 展示约 1s（「已入库/已在库」文案可见）后自动关（AC5.1.1）。
3. 右键菜单三入口：页面（同 W2）/图片（imageData：读图 bytes+文件名）/链接（url），均走同一提交编排。
4. 不可达/未运行/401：popup 失败态明确提示（「Curator 未运行」/「配对失效」）——不排队不缓存不静默丢（AC5.1.2，与 ShareExtension 同语义）；v1 不做浏览器侧拉起主应用（提示语指引）。

## W3. 文章正文抓取（AC5.2.1 / AC5.2.2 / FR3.2 / FR1.5）

1. Capture 点击时 background 以 **activeTab+scripting 按需注入** content script（零常驻宽 host 授权）提取正文（Readability 类，memory-prosthetic wxt 方案）+ 标题/favicon。
2. payload JSON 附 `body`/`title`/`favicon` 三键（u3 解析器已按 BR3.10 暂存接收）；**favicon wire 形态=base64 字符串**（u3 暂存字段为 String）。
3. **C2 增补落地（Q2=A，本 Bolt 内）**：CaptureService.submit 接收可选 body/title/favicon 进 ItemDraft——文章类型正文进条目（详情浮层可读，AC5.2.1）；title/favicon **扩展侧值优先**（比服务端补抓元数据新鲜），favicon base64 解码后走既有 ImageStoring 落盘。C2 additive versioning 合规。
4. 提取失败/正文为空：payload 不带 body → 收录继续为链接+标题条目 + popup 降级提示（AC5.2.2 不阻塞）。

## W4. 提交协议面（C4 消费，协议与 U3 共同演进）

- 扩展只打 `http://127.0.0.1:{port}`（W1 配对态），零其他目的地；multipart 构造 TS 侧单遍实现（boundary/payload/image 两部件，未知部件服务端忽略已在 u3 落地）。
- 200 wire `item` 为四字段子集（u3 code-summary 偏差 8 在案）：popup 只用 `outcome`（created/existing → 均 ✓）；existing 提示「已在库」。

## 错误矩阵

| 失败点 | 呈现 |
|---|---|
| 未配对 | popup 引导去 Options |
| Curator 未运行/通道不可达 | 失败态「Curator 未运行」+指引（不排队） |
| 401（token 失效/被重置） | 失败态「配对失效，请重新配对」→ Options |
| 正文提取失败 | 静默降级链接+标题收录+popup 提示 |
| 4xx/5xx/超时 | 失败态原文案+可重试（手动重点） |

## 契约接缝

- **C4 增补请求（owner=u3，本 Bolt 顺带）**：pairToken 第二凭据（W1）——GET /health 与 POST /capture 均接受主 token 或 pairToken；pair.json 0600；重置配对入口。
- **C2 增补落地（owner=u2 名义，本 Bolt 顺带，Q2=A）**：submit 可选 body/title/favicon 进条目（favicon base64 进、解码落盘）。
- **Swift 侧顺带小改（本 Bolt）**：SettingsView「扩展配对」区（W1 第 1 步——u7 构建边界因此为 extension/ npm + 主应用 Swift 小改两段，均在本 Bolt）。
- 类型识别表：TS 复刻 u2 规则（展示用；不发送 suggestedType，服务端权威识别不变）。
