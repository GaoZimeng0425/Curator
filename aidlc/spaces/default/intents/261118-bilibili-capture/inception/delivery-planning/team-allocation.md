# 团队分配 — bilibili-capture

## 执行者

团队组建阶段按条件跳过(单人 + AI,无人类团队)——全部 Bolt 由 **aidlc-developer-agent(AI,经 conductor 调度)** 执行,用户在关卡与检查点裁决。

## 分配表

| Bolt | Units | 执行者 | 人类角色 |
|---|---|---|---|
| Bolt 1 | u1 | AI(conductor 内联/子代理) | 骨架检查点眼验+批准;审批关卡 |
| Bolt 2 | u2→u3(串行) | AI(同上) | 审批关卡;UI 眼验 |

无多团队 Program Board 需要;协作面收敛为 conductor→子代理派发与关卡问答。
