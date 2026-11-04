# 技术栈决策 — u7-browser-extension

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)（wxt 已定）、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。扩展侧技术选型已由范围锁定（wxt MV3）；本表落具体工具与验证面。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 扩展框架 | **wxt**（MV3，Chrome/Edge 一套 manifest；范围文档锁定）——开发体验与 HMR；零额外运行时 | unit-of-work U7 |
| T2 | 正文提取 | **自包含 Readability 类提取**（@mozilla/readability 或等价轻量库，复用 memory-prosthetic 方案）——content script 按需注入执行；失败返回 null 降级 | FR3.2、fd W3 |
| T3 | 测试 | **vitest**（纯函数内核 typeInference/popupState/pairing/captureClient 的 multipart 构造与 2s 超时——fetch mock 不起真服务）；协议互通由主应用侧 CaptureServerTests 扩展 pairToken 用例承载 | fd 构建与测试边界 |
| T4 | lint/format | **eslint + prettier**（extension/ 目录局部配置；与 Swift 四门并行，互不干涉） | team.md Code Style 精神（本地、不入 CI） |
| T5 | 权限集 | activeTab+scripting+storage+contextMenus；host 仅 `http://127.0.0.1:*`（正文提取按需注入零常驻宽授权） | fd R-04 闭合 |
| T6 | Swift 侧顺带 | SettingsView 配对区 + CaptureServer pairToken（C4 additive）+ CaptureService C2 增补（Q2=A）——全部既有 Swift 工具链（零新依赖） | fd 契约接缝 |

## 工具链

- 扩展构建：`cd extension && npm install && npm run build`（wxt → extension/.output）；加载方式=Chrome `chrome://extensions` 开发者模式「加载已解压」。
- 主应用侧：既有 XcodeGen/Xcode 四门不变。
- 双栈并行验证：extension 的 vitest（**含 coverage——vitest --coverage 汇入 build-and-test 双口径呈报，80% 目标口径与 Swift 侧同判**）+eslint+prettier 三门 + Swift 四门。

