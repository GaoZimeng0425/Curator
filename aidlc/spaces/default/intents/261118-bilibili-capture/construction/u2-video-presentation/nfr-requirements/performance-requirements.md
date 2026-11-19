# 性能需求 — u2-video-presentation

上游:requirements NFR5、functional-spec W1/W2、CodeKB 网格渲染链路。

## NFR-P1 渲染开销

- 角标与 meta 段为纯本地视图;要求:网格滚动帧率无可感退化。口径:**本单元 diff 不新增出网点/URLSession/FileStore 引用**(既有 Kingfisher 图链路为存量消费,非本单元新增)。
- 验证:code review 断言本单元 diff 零 URLSession/FileStore/新增 KFImage 源;用户眼验滚动。

## NFR-P2 状态披露开销

- imageLoaded 为卡片本地 @State,图源变更重置(评审 N-02);要求:重置/置真不引发整卡重排版抖动(仅角标显隐)。
- 验证:SwiftUI 细粒度刷新(卡片既有 Equatable 细粒度模式延续);眼验。

## NFR-P3 段模型开销

- metaSegments 纯函数每次渲染重算,输入仅 item.author(String?)与 item.durationLabel(String?)两个内存字段——开销可忽略,不缓存(避免缓存一致性负担)。
- 验证:函数签名仅依赖上述两输入(code review);无磁盘/网络取数。
