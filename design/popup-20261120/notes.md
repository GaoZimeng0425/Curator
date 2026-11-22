# Popup 重设计说明 · v2.1(2026-11-20)

> **v2.1 修订(2026-11-20 第二轮眼验)**:用户三点反馈——①标题超出(span 未 block 化导致 ellipsis 失效);②类型胶囊未对齐标题(原随两行内容整体垂直居中);③**按钮不应是黄色,要毛玻璃材质**。修法:标题行改为「标题 + 胶囊」同行 flex(胶囊精确对齐标题行,标题 flex:1 中段截断);主按钮整体换毛玻璃材质(半透面板 + `backdrop-filter: blur(18px) saturate(1.7)` + 顶缘高光 + 内外双细描边,墨色文字,浅深两套),**琥珀自此退出按钮,只留在图标与选区**;spinner 随玻璃改墨色,挂起 = 整体透明度 55%(原琥珀 40% 废弃)。v2 深色按钮「压暗琥珀保白字」的待决项随之作废。

> **v2 修订(2026-11-20)**:用户否 v1——「这个设计风格回到了老样式了,看下现代的 apple 风格样式」。v1 的管制台语法(1px 发丝线承担层级、全大写宽距 micro 标签、平涂石墨底、LED 状态灯)整体弃用;v2 转向**现代 Apple(macOS 26 / iOS 18+)视觉语系**。禁投影、禁大写标签、radius≤8 三条 v1 约束解除;渐变仅在扩展图标一处豁免。交付物:`mockup.html`(五状态平铺 + 浅/深/跟随三档切换)、`icon.svg`(squircle 渐变底 + 四档缩放预览)、本说明。

## 一、v1 → v2 关键差异清单

| 维度 | v1(已否) | v2(本稿) |
|---|---|---|
| 层级语法 | 1px 发丝线承担层级,禁投影 | 白卡浮在 #F2F2F7 分层底上,圆角 16 + 柔和环境阴影(黑 8% 大模糊);分隔线降为卡内行间极淡 10% 线,且缩进到与标题文字对齐 |
| 面层 | 暖纸/冷墨双套(Design.swift 值) | iOS systemGroupedBackground 族:浅 #F2F2F7 底 + 纯白卡 / 深 #1C1C1E 底 + #2C2C2E 卡 |
| 标签 | 全大写 + 0.1em 字距 micro | **零全大写**;状态用「句首大写 + 次级灰」常规文案 |
| Curator 状态 | LED 灯 + 大写标签 | Apple 式小圆点(系统绿 #34C759 / 灰 #8E8E93)+ 12px 灰字「Curator 运行中 / 未运行」 |
| 主按钮 | r6、琥珀底 + accentInk 深字、↩ 键帽 | 胶囊 r999、**毛玻璃材质**(v2.1:半透面板 + backdrop blur/saturate + 顶缘高光 + 双细描边)、墨色文字、高 38、按下 scale 0.97;键帽退役 |
| 类型徽章 | 描边芯片(wash 14% + 0.5 边,r4) | Safari/Notes 式淡彩胶囊:同色 15%/20% 底 + 深浅同色字、**无边框**、r999;五类色保留,按 Apple tint 语系重饱和 |
| 成功反馈 | 次级灰 check + 2px 方角倒计时线 | created = 系统绿 check 圆(Apple 成功习语,唯一用绿处);existing = 灰 check 圆(不绿不红,「重复不是错误」口径不变);倒计时改 3px 圆头细条,颜色随 check 圆 |
| 失败 | danger 描边错误框 | 淡红 12% 底圆角卡 + 深红文字 + SF 风格感叹圆标(exclamationmark.circle.fill),主说明 + 副文案 |
| submitting | 2px 发丝轨滑段 | 按钮内嵌 15px 圆环 spinner(v2.1 随玻璃按钮改墨色) |
| 图标 | 裸琥珀字形,深浅底同值 | macOS app icon 语法:squircle 满 bleed 底 + 琥珀纵向轻渐变(仅此一处允许渐变)+ 近白 #FFFBF2 字形 |
| 不变 | — | 中文文案口径、五状态平铺、三档主题切换、单文件零依赖、无 emoji、动效只动 transform/opacity + reduced-motion 降级、琥珀唯一强调色、SF Mono 读 URL/数字 |

## 二、Token 映射(v2)

**面层与文字 = iOS 语义族**(2026-11-20 用户指令 v2;popup 是 Chrome 不透明窗口,材质感由分层模拟):

| 用途 | 浅色 | 深色 | 语义来源 |
|---|---|---|---|
| 弹窗底 base | `#F2F2F7` | `#1C1C1E` | iOS systemGroupedBackground(dark) |
| 内容卡 card | `#FFFFFF` | `#2C2C2E` | iOS secondarySystemGroupedBackground |
| 主字 label | `#1C1C1E` | `#F5F5F7` | iOS label(微降纯黑/纯白) |
| 次字 | 黑@62%(基 60,60,67) | 白@62%(基 235,235,245) | iOS secondaryLabel |
| 三级字(hint) | 同基@34% | 同基@34% | iOS tertiaryLabel |
| 卡内分隔线 | 黑@12% | 白@10% | iOS separator(收紧到极淡) |
| 卡片阴影 | `0 6px 18px` 黑@8% | 黑@38% | 环境层级,替代 v1 发丝线 |

**品牌保留**(语义位来自 Design.swift / tokens.css,数值按 v2 方向调整):

| 用途 | 浅色 | 深色 | 来源 |
|---|---|---|---|
| 主按钮·玻璃面板 | 白@58% | 灰(120,120,128)@26% | v2.1 毛玻璃:材质靠 backdrop blur(18px) saturate(1.7) + 顶缘高光(白@90%/26%)+ 内描边(白@50%/10%)+ 外细环(黑@5%)/深色省外环;墨色文字 = label |
| 按钮挂起 | 整体透明度 55% | 同 | v2.1 禁用档(原琥珀@40% 废弃) |
| 状态点·运行 | `#34C759` | `#30D158` | iOS systemGreen(替代 v1 statusUsing) |
| 状态点·未运行 | `#8E8E93` | 同 | iOS systemGray |
| 成功圆 created / existing | `#34C759` / `#8E8E93` | `#30D158` / `#98989E` | Apple 成功习语 / 冷静灰 |
| danger(仅 failed) | 字 `#D70015`、底红@12% | 字 `#FF6961`、底红@16% | iOS systemRed 族,占 Design.swift `danger` 语义位;要贴品牌旧值则换 `#C0392B`/`#E06F65` |
| 类型胶囊 | 见下 | 见下 | tokens.css 五类色按 Apple tint 重饱和(蓝 #007AFF/#0A84FF、绿 #34C759/#30D158、紫 #AF52DE/#BF5AF2、橙 #FF9500/#FF9F0A 族) |

| 胶囊 | 浅色字/底 | 深色字/底 |
|---|---|---|
| 技术栈 | `#0967D2` / 蓝@14% | `#7ABAFF` / 蓝@20% |
| 文章 | `#1E7D3A` / 绿@15% | `#6CD97F` / 绿@20% |
| 设计图 | `#8B3FC7` / 紫@14% | `#C98AF0` / 紫@20% |
| 视频 | `#B85C00` / 橙@15% | `#FFAB40` / 橙@20% |

(product 类型不出现在扩展场景,五色中四色在用;紫色仍仅限胶囊窄用。)

**结构**:弹窗 356px(320-360 区间)、外边距 16、组间 12;卡片 r16、错误卡 r14、按钮/胶囊 r999;主标题 15/600(-0.01em)、次级 12-13 常规灰、host/数字 SF Mono 12、按钮 15/600;字体链不变 = tokens.css O1 豁免链 `-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC"` + `ui-monospace, "SF Mono"`(Apple 方向下双重合法);动效 spring/ease-out 0.22s(曲线 `cubic-bezier(.2,.8,.2,1)`),按下 scale 0.97、spinner rotate、倒计时 scaleX。

## 三、状态清单

| # | 状态 | 结构 | 要点 |
|---|---|---|---|
| 01 | idle | 卡(页面行 + 状态行)/ 主按钮 / hint | 绿点「Curator 运行中」;毛玻璃主按钮;hint「类型自动识别,收下后先进入待整理」 |
| 02 | submitting | 卡(同上)/ 挂起按钮 | 按钮内墨色圆环 spinner +「收录中…」,无布局跳动 |
| 03 | success-created | 卡(仅页面行)/ 绿 check 圆 + 文案 / 3px 倒计时条 | 「已入库《标题》」中段截断;副行「即将自动关闭」 |
| 04 | success-existing | 与 03 同构 | 灰 check 圆 +「已在库《标题》」,不绿不红,整套反馈不升调 |
| 05 | failed | 卡(仅页面行)/ 红卡 / 挂起按钮 | 「Curator 未运行」+「打开 Curator 应用后即可收录,无需任何配对」;此态页面卡不带状态行(错误卡接管状态语义,避免文案重复);「收录失败/超时」复用同结构换文案 |

## 四、与 app 的一致性

- **v2.1 与 app 同材质**:app 快录面板在 macOS 26 上收录按钮就是系统玻璃(`.glassProminent`)——v2.1 的毛玻璃按钮与之**同材质习语**(app 由系统给玻璃,popup 用 backdrop-filter 模拟),比 v2 的琥珀填充更贴;v1 的深字 r6 按钮则是旧 `PrimaryButtonStyle` 的影子。
- 文案口径逐字不变:「收录」「已入库《…》」「已在库《…》」「Curator 未运行」「打开 Curator 应用后即可收录,无需任何配对」;hint 沿用快录面板「类型自动识别,收下后先进入待整理」。
- 「重复不是错误」:existing 灰 check、不进 danger——与 app 连续收录的就地 ✓ 同口径。
- 提交期克制:app 用小号 `ProgressView` 不阻塞布局;popup 落成按钮内嵌 15px 圆环,同尺寸同位置,零重排。
- 琥珀仍是品牌唯一强调色;类型五色只出现在胶囊徽章,不铺大面积。
- SF Mono 读 host / 数字的纪律保留(「URL/数字用 SF Mono」在 Apple 语系里同样是正字法)。

## 五、实施注意点(popup 落地前)

1. **Chrome 弹窗背景必须不透明**:body 底 = `#F2F2F7`/`#1C1C1E` 直填;「材质感」靠卡/底分层 + 环境阴影 + 按钮玻璃模拟,不要指望窗口级 translucent。按钮的 `backdrop-filter` 在平色底上模糊收益小——玻璃观感主要来自半透面板 + 顶缘高光 + 双细描边,blur/saturate 保留是为将来按钮下有内容(缩略图/hint 变体)时立即成立。
2. `-apple-system` 链即可(Chrome on macOS = SF Pro),`color-scheme: light dark` 仍要设,否则深色滚动条/focus 环残影。
3. **玻璃按钮要点(v2.1)**:文字必须 `var(--label)`(墨/近白),对比由文字色而非面板色保证;挂起走整体 opacity 0.55,不要再造「玻璃禁用色」;深色面板灰(120,120,128)@26% 而非白@低值——白会发灰发闷,系统灰保持「暗玻璃」感。
4. 阴影两档:卡片环境阴影(卡上)+ Chrome 窗口自身阴影(系统给,popup.css 不用画);mockup 里的窗口大阴影只是走查展示,别抄进产品。
5. 动效只动 transform/opacity:spinner = rotate、倒计时 = scaleX、按钮 = scale(.97) + 透明度过渡;曲线 `cubic-bezier(.2,.8,.2,1)` 0.22s;保留 `prefers-reduced-motion` 降级(静态稿已含)。
6. 分隔线只在卡内行间、缩进 48px(= 14 padding + 24 favicon + 10 gap,与标题文字对齐);卡与卡/按钮之间**不画线**,靠间距与阴影。
7. favicon 走 `faviconToDataUrl`(唯一网络豁免);失败兜底 = 灰底圆角单字母芯片(r6,24px),即静态稿所示。
8. 成功态 1.5-2s 自动关闭与 `SUCCESS_AUTOCLOSE_MS` 对齐;倒计时条颜色随 check 圆(created 绿 / existing 灰)。
9. 零配对:无 options 入口;`failed.unreachable` 文案即「Curator 未运行」+「打开 Curator 应用后即可收录,无需任何配对」。
10. 图标:从 icon.svg 的 128 母形导出 PNG 16/32/48/128 填 manifest;渐变只准出现在 icon,UI 内仍禁;16px 靠琥珀 squircle 轮廓先辨认,字形细节其次。
