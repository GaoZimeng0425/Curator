# 性能设计 — u7-browser-extension

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)。ui 类型四件之一。

## popup 即时性（NFR2.4）

- **popup 打开即渲染**：标题/favicon/类型展示用 chrome.tabs 当前标签同步元数据（零网络）——先渲染再异步 GET /health 预探（预探结果只更新状态条，不阻塞交互）。
- **300ms 预算路径**：popup HTML 轻量（原生控件、无框架运行时）+ wxt 构建产物 < 200KB——打开到可交互全在浏览器本地渲染；vitest popupState 断言初始态零异步依赖。
- **2s 提交窗口**：captureClient AbortController 2s 超时（C4 M5）；vitest fake timers 用例断言超时→timeout 态文案。

## 正文提取（NFR3.6）

- content script 按需注入（scripting.executeScript）在页面进程执行 Readability——popup/service worker 主线程零参与；结果经消息回传。
- **3s guard**：Promise.race（提取 vs 3s 计时）——超时/失败返回 null 静默降级（fd W3 第 4 步）；vitest fake timers 双路径断言（超时臂+降级臂）。
- 提取在 Capture 点击后启动（不占 popup 打开预算）；提交不等正文完成时序：正文就绪先行、3s guard 到点即发（不带 body 降级）。

## 验证设计

- 自动层：vitest——popupState 状态机全转移（idle/submitting/success/failed×5 原因）+ captureClient 2s 超时 + 提取 3s guard 双路径（fake timers）+ **提取器静态 HTML fixture 单测**（正文档式正文抽取命中/空正文 null）+ typeInference 表匹配 + pairing 解析/校验。
- 体感层：真机 Chrome/Edge 人验（popup 打开体感/提交反馈/正文收录可读/降级提示）。
