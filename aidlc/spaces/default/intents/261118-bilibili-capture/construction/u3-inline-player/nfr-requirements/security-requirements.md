# 安全需求 — u3-inline-player

上游:requirements NFR4/NFR5、契约 C2 回签版、ADR-002、约束 T2/T7/T8。

## NFR-S1 WebView 隔离

- 独立 WKWebView 实例:javaScriptEnabled=true(播放器必需)、websiteDataStore=.nonPersistent(零持久化 cookie/存储)、不复用关 JS 的正文池(T8);**首载仅 player.bilibili.com(https,ATS);后续主框架导航裁决=allowsMainFrameNavigation 纯函数(外部 link-activation 拦截交系统浏览器;*.bilibili.com 非 link-activation 续载放行——与 functional-spec PR4.2 同口径)**。
- 验证:code review 断言配置四项;allowsMainFrameNavigation 单元矩阵(外部 link-activation/同域续载/首载三轴全覆盖)+眼验。

## NFR-S2 外链拦截

- 外部 link-activation 导航一律 cancel + 系统浏览器;WebView 内不执行站外内容;导航裁决纯函数可测。
- 口径显式化(对抗评审 2026-11-19):「不执行站外内容」指**主框架导航**——子框架与静态资源加载不限域(B 站播放器页正常工作所必需,媒体/弹幕等经 CDN 子请求不受主框架裁决约束);仅主框架受 allowsMainFrameNavigation 裁决。
- 验证:allowsMainFrameNavigation 单元用例(矩阵全覆盖)。

## NFR-S3 零凭据零存储写

- 播放路径零凭据(nonPersistent store 自动);零 FileStore 写;播放判定纯静态解析(不出网换 bvid,C2 回签版)。
- 验证:code review 断言(零 Authorization/Cookie 注入、零 FileStore 引用、videoSupport 纯函数零 IO)。

## NFR-S4 第三方内容边界

- B 站播放器内容按不可信第三方处理:仅呈现于受控 WebView 框内;App 不注入 JS、不读取页面内容;导航结果只消费状态信号(didFail/commit)。
- 验证:code review 断言(零 evaluateJavaScript 调用、零页面 DOM 读取;导航代理仅上抛状态枚举)。
