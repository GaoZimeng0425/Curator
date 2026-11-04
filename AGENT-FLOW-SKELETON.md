# Coding Agent 开发流程骨架（自建起步套装）

> 从 AI-DLC 一周实战裁剪而来。设计原则只有两问：**这扇门挡什么失败模式？错误在这里改比往后改便宜多少？** 答不上来的门一律删。

## 核心模型

- **门 = 强制停止点**，在该点上某类错误被发现/修正的成本最低。
- **守门人三分**：人（品味/优先级/取舍）· 机器（确定性检查，永不疲劳）· 同行 agent（全新上下文，无作者偏见）。能用机器的绝不用人，能用同行的绝不用人。
- **硬停止规则**：门只在真的停下来时存在——**没有人的批准记录，下一阶段不开工**（见 `gate.sh` 的 `require_approval`）。
- **成本公式**：门总成本 ∝ 单元数 × 每单元门数。切单元时就想清楚每刀 ×门数。

## 一页 Checklist（五门流程）

| # | 门 | 触发时机 | 动作 | 守门人 | 通过标准 |
|---|---|---|---|---|---|
| G1 | 复述门 | 接到任务后、动手前 | Agent 复述：任务目标/边界/不做什么/默认假设，人确认「是我的意思」 | 人 | 人回复确认原文进 `APPROVALS.log` |
| G2 | 方案门 | 复述通过后、写码前 | 3-5 行方案：改哪/怎么改/风险；人可改方向 | 人 | 同上 |
| G3 | 机器门 | 代码写完 | 全量测试 + lint + 编译全绿 | 机器 | `./gate.sh checks` 退出码 0 |
| G4 | 盲评门 | 机器门过后 | **换一个新会话的 agent**（不带本上下文）评审 diff：三态裁决 + 按严重级列发现 | 同行 agent | 裁决 READY；发现全 Fixed 或人裁决接受 |
| G5 | 验收门 | 合并/发布前 | 全量回归 + 「这次真的停下来」的人工验收（体感/真值层） | 机器+人 | 机器绿 + 人实际看过并回复 |

**闭环**：每轮结束后问自己两句 learnings——「下次要先知道什么？」「哪扇门该加/该删？」把答案写进本文件 `## 项目规则` 节，下轮自动生效。

## 触发脚本（gate.sh，按项目改前三行）

```bash
#!/usr/bin/env bash
# 用法: ./gate.sh checks | ./gate.sh require_approval <gate名>
set -euo pipefail
APPROVALS="APPROVALS.log"
checks() {
  echo "== G3 机器门 =="
  # ↓ 按项目替换这三行
  xcodebuild test -scheme <Scheme> || exit 1
  swiftlint lint --strict || exit 1
  swiftformat --lint . || exit 1
  echo "G3 PASS"
}
require_approval() {  # 硬停止：没有新的真人批准记录就拒绝放行
  local gate="$1" last_line new_line
  [ -f "$APPROVALS" ] || { echo "无 $APPROVALS——第一扇门还没过"; exit 1; }
  last_line=$(tail -1 "$APPROVALS")
  echo "人工确认 [$gate]（输入 y 并回车才算通过）:"
  read -r new_line
  [[ "$new_line" == y ]] || { echo "未放行"; exit 1; }
  echo "$(date +%FT%T) [$gate] APPROVED by human" >> "$APPROVALS"
  echo "$gate 放行 ✓（上一条：$last_line）"
}
"${1:-checks}"
```

- `checks` = G3；`require_approval <gate>` = G1/G2/G5 的硬停止实现：**必须有人在终端敲下 y** 才落记录，脚本才返回 0。
- `APPROVALS.log` 入 git——它是你的可审计门禁账本。

## G4 盲评 Prompt 模板（发给一个全新会话的 agent）

```
你是独立评审员，与作者无共享上下文。评审以下 diff（附 diff/文件路径）。
输出格式：
  Verdict: READY | NOT-READY | CONCERNS
  Findings: 每条 [P1致命/P2应修/P3建议] 位置 + 问题 + 修法
约束：只依据 diff 与仓库现状判断；不确定的标注「存疑」而非猜；
不许为了通过而建议削弱测试或断言。
```

关键：**新会话**（无沉没成本、不会替作者辩护）；NOT-READY 要带轮次上限（我们用的 2 轮，超限升级给人裁决）。

## 按任务量选档位（避免重轨跑小车）

| 档位 | 适用 | 走哪些门 |
|---|---|---|
| 轻轨 | 修 bug、小改动 | G3 + G5（回归绿+人扫一眼 diff） |
| 中轨 | 小功能 | G1 → G3 → G4 → G5 |
| 重轨 | 正经功能（多模块/有架构决策） | 全五门 + 按模块切单元（每个单元走一遍，单元数尽量 ≤3） |

## 项目规则（learnings 闭环，持续追加）

- （示例）NEVER 为让门变绿而跳过/削弱既有测试——契约红灯时修实现或升级契约。
- （示例）环境偶发（如 UI 测试被覆盖窗拦截）先隔离复跑确认偶发，再整体重跑；不削弱用例。
- （追加你的……）
