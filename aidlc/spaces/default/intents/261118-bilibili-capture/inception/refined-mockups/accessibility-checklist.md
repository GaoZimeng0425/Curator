# 无障碍清单 — bilibili-capture(WCAG 2.1 AA 桌面基线)

## 键盘操作

- [x] 播放键:Tab 聚焦、Enter 触发(AC4.1.6);焦点环=既有琥珀 focus 环,非仅颜色
- [x] 「在 B 站打开」回退:系统按钮,键盘可达
- [x] Esc 收浮层并停播(既有行为 + WebView 卸载联动)
- [x] 无键盘陷阱:WebView 内部交互属 B 站播放器;收浮层/Esc 始终可离开

## 对比度

- [x] 时长角标:白字 vs 黑 60% scrim,≥4.5:1(Palette.badgeScrim 提案值)
- [x] 播放键图标:白 play.fill vs 黑 40% 底,≥3:1(图形对象)
- [x] 不可用文案:既有次要文字色(体系内已达标)

## 信息冗余(不只靠颜色)

- [x] 时长:角标(视觉)之外,详情 meta 行有文字呈现
- [x] 不可用态:文案+按钮,非仅压暗
- [x] 状态 LED 语义不变(既有体系)

## 屏幕阅读/语义

- [x] 角标 .accessibilityHidden(装饰性重复信息)
- [x] 播放键带 accessibilityLabel「站内播放」
- [x] WebView 内容不宣称无障碍(第三方播放器,如实声明范围)

## 动效

- [x] 新增动效仅 transform/opacity(hover 放大、封面淡入),≤0.2s;无闪烁内容
