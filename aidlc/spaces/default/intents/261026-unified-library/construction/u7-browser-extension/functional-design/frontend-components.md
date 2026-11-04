# 前端组件 — u7-browser-extension

> 输入：[功能规格 functional-spec](functional-spec.md)、DESIGN.md v5 ExtensionPopup。wxt（MV3，Chrome/Edge 一套 manifest）；TypeScript；独立 npm 构建于 `extension/` 目录（不入 Xcode 工程）。

## 组件层级

```text
extension/（wxt 项目）
├─ entrypoints/
│  ├─ popup/（ExtensionPopup 320×140：标题+favicon+TypeBadge 复刻+Capture 按钮；
│  │   打开即 GET /health 预探；状态机 idle→submitting→success(✓ 约 1s 后自动关)
│  │   /failed(原因文案+引导)；aria-live 状态播报）
│  ├─ options/（配对页：粘贴配对串→GET /health 校验→chrome.storage.local 持久；
│  │   已配对态显示 host+重置）
│  └─ background.ts（service worker：右键菜单三入口注册+消息编排中枢
│      +activeTab/scripting 按需注入 content script）
├─ content/（正文提取：Readability 类抽取，memory-prosthetic 方案；
│   **按需注入**（scripting.executeScript）——零常驻宽 host 授权；
│   失败返回 null 静默降级）
├─ core/
│  ├─ pairing.ts（配对态存取/解析粘贴串/GET /health 健康校验）
│  ├─ captureClient.ts（multipart 构造+POST /capture+X-Curator-Token+**2s 超时**
│  │   （C4 M5 口径）；仅 127.0.0.1 目的地断言）
│  ├─ typeInference.ts（u2 规则 TS 复刻：域名/模式表→类型；纯函数、仅展示）
│  └─ popupState.ts（状态机纯函数：idle/submitting/success(outcome 文案)/
│      failed(unpaired/unreachable/unauthorized/serverError/timeout 枚举)）
└─ wxt.config.ts / package.json（MV3 manifest、权限最小集：
    activeTab、scripting、storage、contextMenus；
    host 权限仅 http://127.0.0.1:*——正文提取靠 activeTab 临时授权按需注入）
```

**主应用侧顺带（本 Bolt，Swift）**：SettingsView 新增「扩展配对」区（配对码展示/一键复制/重置配对（确认弹层））；CaptureServer 侧 pairToken 读取/比对与 pair.json 落盘（C4 增补，owner=u3 名义顺带）。

## 状态设计

- popup 无持久态；配对态=chrome.storage.local（pairToken+host:port）。
- popupState 纯函数状态机（可测内核）：事件（capture/result/error/unreachable/unpaired）→ 状态转移与文案 key。
- background 消息面：popup→background「submitCurrentTab」；右键→background「submitContext(kind)」。

## 交互流与校验

- 配对串格式 `host:port:token`（或 JSON）解析容错；校验失败内联原因。
- popup 打开即 GET /health 预探：401→配对失效态、请求失败→未运行态、200→正常。
- Capture 期间按钮禁用+进行中；2s 超时按 timeout 呈现（不等服务端 5s 竞速）。
- existing/created 文案区分（「已在库/已入库」），✓ 展示约 1s 再自动关。

## API 集成点（C4 消费）

- GET /health（配对校验与 popup 预探）+ POST /capture（multipart：payload JSON[+body/title/favicon 暂存键]+可选 image；X-Curator-Token=pairToken）。
- 200 wire：{outcome, item 四字段子集}——popup 只消费 outcome。

## 可访问性基线

popup/options 原生 HTML 控件（button/input）键盘可达+标签清晰；状态变化 aria-live 提示（扩展面轻量，不上框架）。

## 构建与测试边界（对齐 tech-stack，nfr 阶段定稿细化）

- `npm run build`（wxt → extension/.output）；`npm test`（vitest：typeInference/popupState/pairing 解析/captureClient multipart 构造与超时——纯函数+fetch mock，不起真服务；协议互通由主应用侧 CaptureServerTests 扩展 pairToken 用例承载）。
- lint/format：eslint+prettier（extension/ 目录局部配置，与 Swift 门互不干涉）。
