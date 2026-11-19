# 性能需求 — u3-inline-player

上游:requirements NFR4、functional-spec W1、ADR-002。

## NFR-P1 WebView 生命周期

- 点击前零 WebView 实例;切条目/Esc 即销毁(dismantle stopLoading);同一时刻至多一个播放器实例。
- 验证:code review 断言(懒加载门控+销毁钩子);用户眼验(长会话切换条目内存不涨,Activity Monitor)。

## NFR-P2 播放启动延迟

- 点击播放键到 B 站播放器出画面,目标 <3s(网络正常时;B 站侧加载不受控,如实口径)。
- 验证:用户眼验;不设自动化门(第三方加载)。

## NFR-P3 详情页渲染

- cover 态为纯 SwiftUI(Kingfisher 既有链路),渲染开销与既有封面卡同量级(同为本地视图+图缓存);unavailable/degraded 同为本地视图。
- 验证:cover 态无 WebView 实例(code review 懒加载门控);SwiftUI 视图 diff 仅按 item 与状态驱动(不引入额外计时器/轮询——超时计时器仅在 playing 态存在,进入 unavailable/卸载即取消)。
