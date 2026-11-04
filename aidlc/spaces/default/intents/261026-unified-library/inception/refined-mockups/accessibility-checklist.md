# 无障碍清单 — Curator 统一资料库（平台基线，草图 Q6=A）

> 标准：全键盘可达 + VoiceOver 基本可用（个人工具的实用基线，非全量 WCAG AA 认证）；桌面 macOS 单平台，触控目标规则不适用。

## 键盘可达（全部功能可无鼠标完成）

| 区域 | 键位 | 覆盖 |
|---|---|---|
| 全局 | ⌘⇧C 唤起收录；⌘F 搜索；⌘1-4 详情聚焦时设状态 | M4 / M1 / FR6.4 |
| 画廊网格 | ↑↓←→ 卡片间移动（琥珀 focus ring）；Return 开详情；空格 多选 | M1/M2 |
| 瀑布流 | 同上；⌘点选的键盘等价 = 空格切换选中 | M2 |
| 大图浮层 | ←→ 切换；Esc 关闭；焦点陷阱在浮层内、关闭回原卡片 | M2 |
| 收录面板 | Enter 收录；Esc 取消；Tab 顺序 输入→类型→note→tags | M4 |
| 详情浮层 | Esc 关闭；Tab 循环；分段控件 ←→ | v4 沿用 |

焦点指示：所有可交互元素琥珀 focus ring（≥2pt，对底 ≥3:1）；不使用 outline:none。

## VoiceOver（基本可用）

| 元素 | 标签策略 |
|---|---|
| 卡片（五类） | accessibilityLabel = 「{类型名}：{名称}」，类型不依赖颜色（角标有 Symbol） |
| 图片卡/大图 | label = 「设计图：{名称}」；大图浮层为 image role |
| TypeBadge | 装饰性（accessibilityHidden），语义并入卡片 label |
| 收录面板 | dialog role；焦点初始输入框；成功/降级 toast 用 announcement（aria-live 等价） |
| 迁移进度 | 进度条可读当前步骤；差异清单为表格语义 |
| 类型色 | 永不作为唯一信号：TypeBadge 始终图标+颜色双编码（对比度 §design-system-mapping） |

## 对比度

- 文本：全部走系统语义色（label/secondaryLabel），由系统保证。
- 非文本 UI：类型五色 Symbol 对 14% 底 ≥3:1；琥珀 focus ring 对底 ≥3:1；状态圆点沿用 v4（1.5pt 窗口底描边圈）。

## 减少动态效果

- 尊重系统「减弱动态效果」：浮层切换/瀑布流加载动画在该设置下禁用（v4 已有投影/动画基线，新增动画遵循同一开关）。

## 已知边界（如实记录）

- VoiceOver 仅覆盖核心路径（浏览/搜索/收录/详情），未承诺完整遍历测试。
- 不做多指针/触控板手势的 VoiceOver 替代（个人工具基线）。
