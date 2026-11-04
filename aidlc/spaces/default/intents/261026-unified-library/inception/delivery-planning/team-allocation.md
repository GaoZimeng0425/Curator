# 团队分配 — Curator 统一资料库

> 单人项目（团队组建阶段按条件跳过）：全部 Bolt 由 **aidlc-developer-agent（AI 开发者）** 执行，项目所有者（用户）在每个单元完成检查点审批。mob = 一组协同工作的角色（本项目中即 AI 角色组合，无人类同事）。

## 分配表

| Bolt | Unit | 执行者 | 设计主导 | 检查点审批 |
|---|---|---|---|---|
| B1-B7 | U1-U7 | aidlc-developer-agent | 按单元 kind 由 architect/product/design 角色主导对应设计阶段（AI 内联承担，collaborators off） | 项目所有者（每单元一次，unit-major） |

角色映射（AI 内联，非独立 mob）：U1/U2/U3/U6（library）设计由架构师视角主导；U4/U5/U7（ui）由设计师+架构师视角主导；产品验收标准全部来自 stories.md 的 AC。

## 角色与单元 kind 的对应

| 单元 kind | 设计主导视角 | 对应组件（见 [组件目录](../domain-design/components.md)） |
|---|---|---|
| library | 架构师 | ItemStore/UserStateStore/CaptureService/MetadataFetcher/ImageStore/CaptureServer/MigrationRunner/LibraryQuery |
| ui | 设计师 + 架构师 | Presentation/BrowserExtension/ShareExtension |

