# 单元依赖(DAG)— bilibili-capture

## Edges(拓扑)

```yaml
units:
  - name: u1-bilibili-capture-pipeline
    kind: library
    depends_on: []
  - name: u2-video-presentation
    kind: ui
    depends_on: [u1-bilibili-capture-pipeline]
  - name: u3-inline-player
    kind: ui
    depends_on: [u1-bilibili-capture-pipeline]
```

## 集成点

- u2/u3 → u1:WikiItem 的 author/duration 字段与 durationLabel;BilibiliVideoLink 的 playerURL/item.url 解析(u3)。
- 无跨单元 API/事件——同一 app 内直接函数调用,契约由组件目录钉定。

## 并行机会

- u2 与 u3 互不依赖:u1 完成后可并行(多个合法拓扑序:u1→u2→u3 / u1→u3→u2 / u1→{u2∥u3})。

## 骨架单元

u1-bilibili-capture-pipeline 是解析序第一个单元(唯一零依赖):它自身端到端可运行(收→归一→补全→判重→落盘,网格封面随既有 cover 字段即刻可见),不依赖 u2/u3 即可演示与眼验——满足走通骨架「先于后续单元跑通真实链路」的要求。

(本文件只描述拓扑;先谁后谁的经济顺序属 Delivery Planning。)
