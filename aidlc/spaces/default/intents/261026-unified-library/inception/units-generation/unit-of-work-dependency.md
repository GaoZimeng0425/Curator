# Unit 依赖 DAG — Curator 统一资料库

> 拓扑 ONLY：只描述"谁依赖谁"；实现次序的经济决策（先做什么、为什么）属交付规划（2.9）。

## 机器可读边表

```yaml
units:
  - name: u1-library-core
    kind: library
    depends_on: []
  - name: u2-capture-core
    kind: library
    depends_on: [u1-library-core]
  - name: u3-capture-channels
    kind: library
    depends_on: [u2-capture-core]
  - name: u4-gallery-ui
    kind: ui
    depends_on: [u1-library-core]
  - name: u5-design-gallery
    kind: ui
    depends_on: [u1-library-core, u4-gallery-ui]
  - name: u6-migration
    kind: library
    depends_on: [u1-library-core]
  - name: u7-browser-extension
    kind: ui
    depends_on: [u3-capture-channels]
```

## 依赖说明

| 边 | 集成点 | 内容 |
|---|---|---|
| u2 → u1 | ItemStore 接口 | 判重查询与条目落库（canonicalKey） |
| u3 → u2 | CaptureService 接口 | HTTP/分享提交转收录编排；图片经 ImageStore 落盘 |
| u4 → u1 | ItemStore/UserStateStore/LibraryQuery | 画廊读写与列表求值 |
| u5 → u1 | ImageStore 引用（经 u3 的文件边界声明）/ ItemStore | 图片加载与条目读取 |
| u5 → u4 | v5 设计语言与分区骨架 | 瀑布流挂接设计图分区、复用卡片/浮层骨架 |
| u6 → u1 | ItemStore/UserStateStore 写入 | 迁移落库与状态搬移 |
| u7 → u3 | 本地 HTTP 协议（POST /capture + token） | 扩展提交；协议契约由 u3 拥有，u7 侧可先以 mock 开发 |

注：ImageStore 组件归属 u3 单元（收录链路的文件边界），u5 对它的依赖是**运行时接口依赖**（图片路径解析/缩略图），在 DAG 上经 u1 的 imageFileRef 属性间接传递，故 u5 显式依赖只列 u1 与 u4；接口契约在契约设计阶段钉死。

## 并行机会（多种有效拓扑序）

- 互不依赖可并行：{u2, u4, u6}（都只依赖 u1）；{u3, u5} 在各自前置完成后可并行；u7 在协议 mock 下可与 u3 并行开发（联调在 u3 之后）。

## 薄切片位置（skeleton: on）

DAG 解析序中 **u1-library-core 为首个单元**：含最小五类画廊薄 UI 与内置调试收录入口，可独立运行并端到端验证 收→存→显→搜（对齐团队实践 Walking Skeleton ON）。后续单元在其上铺量。
