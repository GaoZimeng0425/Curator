# 安全测试指令 — bilibili-capture

## 口径

安全 NFR 验证=code review 断言(评审已核)+契约测试钉桩(写而在场):

- u1 NFR-S1(出网收口 GET 原语族)/S2(ATS/pic 升 https/非 http(s) 置 nil)/S3(无凭据)/S4(响应信任边界)——MetadataFetcherBilibiliTests fixture 钉桩;
- u3 NFR-S1(WebView 隔离四配置)/S2(外链拦截纯函数)/S3(零凭据零写)——InlinePlayerTests 钉桩。

无渗透/DAST(单人本地工具,无公网面;发明即过度设计)。

## 执行

收口 build.sh 门 A(全量 XCTest 含安全钉桩)或用户点名。
