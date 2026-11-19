# 粗略线框问卷 — bilibili-capture

> 本阶段问题全部可由既有事实推导(DESIGN.md=v7 现行 UI 事实、仓库既有交互、范围文档),按用户授权代答;推导链注明。

## Q1. [设计] 主要入口与关键界面?

- A. 改造三个既有界面:网格卡片(封面区+脚行)、详情页(meta 行/描述与正文之间)、无新界面;收录入口(快捷面板/扩展/MCP)零改动
- X. Other (please specify)

[Answer]: A(代答:范围文档 S5-S7 全部挂在既有界面,无新屏)

## Q2. [设计] 核心用户流(快乐路径)?

- A. 收录 b23/BV 链接(任意入口)→ 库里出现完整视频条目 → 网格看封面+时长 → 单击选中 → 详情页点播放键 → 站内观看
- X. Other (please specify)

[Answer]: A(代答:意图声明价值流 + Q9 内嵌播放器)

## Q3. [设计] 信息层级?

- A. 网格卡:封面(主导)> 标题 > 摘要 > favicon/状态脚行;时长为封面上次级角标。详情:标题 > 描述 > 播放区 > 正文
- X. Other (please specify)

[Answer]: A(代答:沿用 WikiGridCard/WikiDetailView 既有层级,视频元素按此插入)

## Q4. [设计] 既有设计系统与 UI 模式?

- A. DESIGN.md(v7 吸收 §0)+ Design.swift token:1px 发丝线、micro 标签 10-11px、SF Mono/monospacedDigit 数字、LED 状态灯、琥珀 accent、scrollerGutter 16pt、密度 compact/regular 双档;样式值零魔法数
- X. Other (please specify)

[Answer]: A(代答:DESIGN.md 是 UI truth——新元素(时长角标/播放键)全部 token 化)

## Q5. [设计] 设备/形态?

- A. 仅 macOS 桌面(SwiftUI/AppKit);网格自适应 220-340pt 卡宽、列表/网格两模式、密度双档
- X. Other (please specify)

[Answer]: A(代答:仓库现状)

## Q6. [设计] 无障碍要求?

- A. 沿既有基线:全程键盘可用(播放键 Tab+Enter;Esc 收起浮层既有);对比度达标;状态不只靠颜色(LED+文字);播放器内部交互属 WebView(B 站播放器自身无障碍)
- X. Other (please specify)

[Answer]: A(代答:macOS 桌面基线,无移动端)

## Q7. [设计] 需要新增的视觉元素清单?

- A. 三件:时长角标(封面对叠)、播放键(封面中央圆形)、播放器区(16:9 WebView)——均走 Design token
- X. Other (please specify)

[Answer]: A(代答;最终样式由精化线框阶段+用户眼验定)
