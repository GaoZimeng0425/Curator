# 安全需求 — u1-bilibili-capture-pipeline

上游:requirements NFR1/NFR3、契约 C3、约束登记 T1/T2/R1、functional-spec W1/W2。

## NFR-S1 出网面收敛

- B 站分支全部出网(短链解析/元数据/未来任何补充)必须经 `MetadataFetcher` 的 **GET 原语族**收口——get() / getOnce() / 短链解析变体 resolveRedirectURL 同一审计面(同一会话工厂、GET 显式钉死、同两层超时/字节封顶/禁缓存纪律):GET-only、请求级 8s/资源级 15s、字节封顶(元数据 512KB/短链 4KB)、重定向 ≤5 跳——与既有全仓出网口径一致。
- 验证:code review 对照 MetadataFetcher.swift 收口结构;契约测试钉 GET-only 与封顶常量;短链解析的两种会话形态(自动跟跳 200+最终 URL / 手动 3xx 逐跳)由 URLProtocol 桩用例钉死(自动跟跳形态以「终态响应携带最终地址」模拟——桩下系统不自动跟跳,复审 N-01)。
- 措辞修订(2026-11-19 对抗评审):原「经 `MetadataFetcher.get()` 唯一收口」的字面排除了短链解析变体——其正确形态必须从响应对象取最终地址(生产会话自动跟跳后 3xx 不交回调用方),get() 的超限上抛路径丢弃响应对象、做不到;原评审遗留 P3「BR1.2 措辞补『经 get() 收口』」同步按本修订(「经 GET 原语族收口」)理解。

## NFR-S2 ATS 与传输

- 出网与图床地址仅 https;pic 图床 http 一律升级后落盘(NFR3,BR2.1);pic 为协议相对地址(`//i0.hdslb.com/…`)或其它非 http(s) scheme 时按形状异常处理——cover 置 nil 走既有站点图标回落,不猜不拼。
- 验证:cover 字段落盘值断言;契约 fixture 增补 http 样本与协议相对/异常 scheme 样本各一。

## NFR-S3 无凭据/无敏感面

- 公开 API 无鉴权、不携带 cookie/登录态;不请求任何用户私有数据;失败不重试(幂等收录,无副作用放大)。
- 平台条款口径:仅元数据消费,不做账号自动化(R1)。
- 验证:code review 断言 B 站分支请求经 makeSessionConfiguration() ephemeral 会话构造、零 Authorization/Cookie 头注入;契约测试断言 B 站分支出网次数=1(短链另+1)且代码路径无重试分支。

## NFR-S4 响应数据信任边界

- API 响应按不可信输入处理:容错解码(缺键→nil)、字段长度约束(description≤500 既有口径)、不执行响应内任何内容;标题/作者等仅作文本渲染(SwiftUI 原生转义)。
- 验证:畸形响应 fixture(缺键/超长/类型错)不崩、不落垃圾字段。
