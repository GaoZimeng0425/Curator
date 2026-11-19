# 精化线框问卷 — bilibili-capture

> 设计决策均可由已批产物(粗线框/故事 AC/DESIGN.md token 体系)推导;视觉终裁按惯例留构造检查点用户眼验。按授权代答,推导链注明。

## Q1. [设计] 每个故事在 UI 上怎么落?

- A. US1-3 无新 UI(后台);US4=播放区三件子组件(封面播放区/播放器/不可用回退);US5=角标+meta 行;US6 无新 UI(验证)
- B. 另加新屏
- X. Other (please specify)

[Answer]: A(代答:粗线框零新屏裁定)

## Q2. [设计] 交互模式?

- A. 原位状态切换(封面态→播放态→不可用态),无模态无向导;渐进披露(懒加载 WebView)
- B. 弹窗播放
- X. Other (please specify)

[Answer]: A(代答:与既有「浮层详情/Esc 收起」语言一致)

## Q3. [设计] 每屏状态?

- A. 加载(骨架/淡入既有)/空(无 cover 退化胶囊行)/错误(不可用回退)/成功/部分(存量无字段)五态,粗线框 W1-W4 已画,精化补 token 值
- X. Other (please specify)

[Answer]: A(代答)

## Q4. [设计] 设计系统对齐?

- A. 全部新样式进 Design.swift token(角标/播放键/播放区);复用 cardMeta/monospacedDigit/Radius/Spacing/hairline/琥珀 accent;不新造组件库
- X. Other (please specify)

[Answer]: A(代答:DESIGN.md §0 零魔法数)

## Q5. [设计] 无障碍基线?

- A. 播放键键盘可达(Tab/Enter,焦点环既有);对比度:角标白字于黑 60% scrim ≥4.5:1;信息不只靠颜色(时长文字在 meta 行);WCAG 2.1 AA 桌面基线
- X. Other (please specify)

[Answer]: A(代答)

## Q6. [设计] 响应式/断点?

- A. 无新断点:网格自适应 220-340pt 既有;播放区随详情宽 16:9;紧凑/常规密度双档沿用
- X. Other (please specify)

[Answer]: A(代答:macOS 单平台)
