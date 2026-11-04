# 安全需求 — u7-browser-extension

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C4）。子号沿用全局 NFR 编号体系（u1: 1.1/3.1/7.1/7.2；u2: 7.3/7.4；u3: 2.3/3.4/4.5/4.6/5.2/6.2/7.7/7.8/7.9；u4: 1.2/2.1/2.2/3.2/3.3/7.5/7.6；u5: 3.5/4.7/6.3；u6: 4.1-4.4/5.1/6.1）。

## 认证与授权

扩展经 pairToken（Q1=B）接入 C4：pairToken 独立生命周期（生成一次、0600 落盘、用户可重置），与主 token 并行接受（恒定时间比对、401 同构沿 u3 既有实现）；无用户认证面（本地单用户）。

## 数据保护与可测需求行

| ID | 需求 | 追溯 |
|---|---|---|
| NFR7.10 | **扩展网络面收敛到回环**：扩展自身代码仅向 `http://127.0.0.1:{port}` 发起 fetch/XHR（manifest host 权限仅 127.0.0.1，代码层目的地断言测试钉死）；**favicon 展示形态=data: URL**（chrome.tabs 抓 favIconUrl 后转 data: 再入 `<img>`，或直接不显示——favIconUrl 子资源加载不受 host 权限约束，明示排除在「仅 127.0.0.1」断言之外并记入目的地断言的豁免清单）；正文提取为浏览器进程内 DOM 操作零网络 | NFR7、fd W4 |
| NFR7.11 | **pairToken 准入控制集**：SecRandomCopyBytes ≥128bit 生成、持久化 0600、不写入扩展可读之外的任何日志/粘贴板之外的通道；「一键复制」经 NSPasteboard 短暂驻留（用户主动行为）；重置配对后旧 pairToken 立即失效（服务端删除 pair.json 并在下一次比对拒绝） | NFR7、fd W1、主 token 轮换语义 additive 补记（u3 侧子号） |
| NFR6.4 | **扩展 UI 可访问性基线**：popup/options 原生控件全键盘可达、标签清晰、状态变化 aria-live 播报（成功/失败/进行中）——**验证**：popupState 状态机用例断言每态携带 aria-live 文案 key（vitest 自动）+ 浏览器人工键盘走查（体感清单） | NFR6、fd 可访问性节 |
| NFR2.4 见 performance-requirements | — | — |

## 威胁考量

- **恶意页面 ↔ 扩展**：content script 在页面上下文只读 DOM 提取正文/标题/favicon（无 eval、不注入脚本回页面）；提取值作为**不可信输入**进 multipart——服务端 u3 三层不可信口径（部件白名单/未知键暂存）已承接；扩展侧不渲染页面内容（popup 只显示标题文本，textContent 赋值无 innerHTML）。
- **pairToken 泄露面**：等同 u3 主 token 准入控制集（u3 侧子号）分析——本机同用户进程可读 0600 文件超出 ADR-002 威胁模型；重置配对为回收手段。
- **权限最小化**：activeTab（临时）/scripting（按需注入）/storage（配对态）/contextMenus——零常驻宽 host 授权，无 `<all_urls>`。
- **不执行通道内容**：扩展不渲染不求值服务端响应体（只读 outcome 字段）。

## 合规

无外部合规约束；浏览行为数据不出设备（正文/标题/favicon 仅进回环通道）。
