# 性能需求 — u7-browser-extension

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)。ui 类型按 `produces_kinds` 产性能需求。

## 性能目标（继承 inception NFR 并拆子号）

| ID | 需求 | 验证 |
|---|---|---|
| NFR2.4 | **popup 交互即时**：点扩展按钮→popup 可交互（预探/类型识别/按钮可用）< 300ms（正文提取异步不阻塞交互，NFR2 的扩展侧）；提交反馈在 2s 超时窗口内必达（C4 M5） | 自动：vitest popupState 状态机即时转移断言 + fetch mock 计时；体感：真机浏览器人验 |
| NFR3.6 | **正文提取不卡 popup**：Readability 提取在 content script 异步执行，popup 主线程零阻塞；提取失败/超时（3s 内 guarded）静默降级不阻塞提交路径 | 自动：提取函数纯 JS 单测（静态 HTML fixture）+ 降级路径断言 + **3s 超时臂用 fake timers 用例**（vi.useFakeTypes 计时推进断言降级触发） |

## 资源约束

- popup 320×140 轻量（原生 HTML，无框架运行时）；service worker 按需唤醒（MV3 事件驱动）。
- 扩展构建产物体积目标 < 200KB（未压缩，不含 sourcemap）——wxt/TS 编译不加运行时依赖。
