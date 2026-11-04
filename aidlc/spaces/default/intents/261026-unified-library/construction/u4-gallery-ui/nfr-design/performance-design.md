# 性能设计 — u4-gallery-ui

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)。ui 类型四件之一；本阶段 Q1=A 缩略图 Kingfisher 本地加载。

## 查询与派生（NFR1.2 / NFR3.3）

- **Model 派生模式**：GalleryModel 持输入（分区/搜索词/筛选/排序），结果经 U1 纯函数查询即时派生——@Observable 输入变更触发单次重算（千条 <10ms 量级，U1 基准 13ms 实测支撑），防抖仅搜索框 ≤50ms 合并 keystroke。
- **计时断言设计**：XCTest 对 Model「输入设定→结果数据就绪」计时（千条合成样本）；与 U1 数据侧断言（u1 自有铸号）互补构成双层。

## 面板唤起（NFR2.1）

- **NSPanel + Carbon 热键**：热键回调→面板 Model 构建→视图首帧数据就绪的路径全在主线程同步完成（无异步等待），300ms 预算主要花在 SwiftUI 首次构建——面板视图保持轻（毛玻璃样式 + 单输入焦点），复杂区（技术栈变体）懒加载到展开时。

## 滚动与缩略图（NFR3.2）

- **LazyVGrid 惰性网格**：只实例化可视行；卡片视图轻量（TypeBadge/文本/圆点，无阴影层叠）。
- **缩略图（Q1=A）**：C3 resolve 只读面拿文件路径 → `KFImage(fileURL)` Kingfisher 本地加载——现成磁盘/内存缓存、降采样（processor 按卡片尺寸）、异步不阻塞滚动、渐进呈现；缓存策略沿用默认（内存+磁盘）。设计图占位期与其他类卡片同构。
- **帧率验收**：Debug 菜单千条样本人验（双层口径的手动层）；Instruments 抽查留作诊断手段不入门禁。

## 错误与降级呈现（NFR5.1 子号派生）

- 三态（空/加载/错误）与缺图占位为呈现层降级面：任何取数失败不白屏不崩版（functional-spec 三态节）。

## 提交流程反馈（NFR2.2 口径锚定）

- 面板挂起期上限**以 C2 契约口径为准**（本设计不引具体数字；u2 侧 timeoutIntervalForResource 4s/GET 的实现对 U4 表现为 submit 返回或错误，进行中状态覆盖全程）。
