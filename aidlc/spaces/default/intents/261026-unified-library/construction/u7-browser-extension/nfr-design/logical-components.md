# 逻辑组件 — u7-browser-extension

> 输入：[性能设计 performance-design](performance-design.md)、[安全设计 security-design](security-design.md)、[组件 frontend-components](../functional-design/frontend-components.md)。双栈组件清单（extension npm + Swift 顺带），桥接 NFR 设计与 Infrastructure Design。

## 组件清单（扩展侧，extension/）

| # | 组件 | 职责 | NFR 落点 |
|---|---|---|---|
| EC-1 | popupState.ts（纯函数状态机） | 五原因失败枚举+ariaLive 文案映射+成功 1s 停留计时语义 | NFR2.4/6.4 |
| EC-2 | captureClient.ts | multipart 构造+2s AbortController+目的地白名单断言 | NFR2.4/7.10 |
| EC-3 | pairing.ts | 配对串解析/GET /health 校验/chrome.storage 存取 | fd W1 |
| EC-4 | typeInference.ts（纯函数） | u2 规则 TS 复刻（仅展示） | fd W2 |
| EC-5 | content/ 提取器 | Readability+3s Promise.race guard+null 降级 | NFR3.6 |
| EC-6 | popup/options/background UI | 原生控件+aria-live | NFR6.4 |

## 组件清单（Swift 侧顺带，本 Bolt）

| # | 组件 | 职责 | NFR 落点 |
|---|---|---|---|
| SC-1 | PairTokenStore（CaptureChannels/ 新文件） | pair.json 生成/0600 原子写/重置替换/现读 | NFR7.11 |
| SC-2 | CaptureServer 鉴权扩展 | 双凭据恒定时间比对（主∥pair 各自比对，任一命中）；401 同构不变 | NFR7.11 |
| SC-3 | SettingsView 配对区 | host:port+配对码展示/一键复制/重置确认 | fd W1 |
| SC-4 | CaptureService C2 增补 | 可选 body/title/favicon 进 ItemDraft（favicon base64 解码→ImageStoring） | Q2=A/AC5.2.1 |

## 隔离与爆炸半径

- EC-1/EC-4 纯函数零依赖；EC-2/EC-3 唯一网络出口（目的地断言钉死）；提取失败域=单次提交降级（不扩散）。
- SC-1/SC-2 改动半径=CaptureServer 鉴权函数+新文件（既有 401/常量时间语义不动）；SC-4 增量字段（既有 submit 路径零变更）。

## 测试边界

| 套件 | 覆盖 |
|---|---|
| extension vitest | EC-1 状态机全转移+ariaLive 映射/EC-2 multipart+2s 超时+目的地断言（favicon 抓取为唯一豁免条目）/EC-3 解析容错/EC-4 表匹配/EC-5 3s guard 双路径（fake timers）+静态 HTML fixture 提取单测 |
| Swift CaptureServerTests 扩展 | pairToken 200/401 字节级一致/重置后旧值 401/pair.json 0600/health+capture 双凭据 |
| Swift CaptureServiceTests 扩展 | body/title/favicon 进条目回读（C2 增补）/favicon base64 解码落盘 |
| 真机体感 | 配对→收录→正文可读→重置失效→键盘走查 |
