# 方向确认 · Curator Reader 安卓 Pad 适配线稿（2026-11-29）

## 三方向门：豁免

理由：**同一项目内已选定方向后的迭代**，不是新的视觉方向。

- 视觉语言早已定稿：`android/.../ui/theme/Theme.kt` 的令牌（纯黑底 / Surf 卡片 / 三级墨 / 描边签 / 浅底黑字胶囊）与 `design/DESIGN-MOBILE.md` 的标准件刻度。线稿里每个尺寸都取自这两处，没有新起风格。
- Pad 的结构也已由用户在 herdr-chat-bridge 拍过板（`.scratch/android-pad/spec.md`，2026-11-21 / 22 逐轮）：单断点 840dp、`ListDetailPaneScaffold` 双栏、右栏三态、选中态不走路由。本稿把那套结构映射到 Curator。

用户原话（2026-11-29）：「开始实现 Pad 适配，只做安卓 Pad」，随后「可以开 herdrbridge 那个项目都适配」。
「开」我读作「看」（语音输入同音）：参考 herdr-chat-bridge 的 Pad 适配做法。若理解有误请指出。

## 展示了什么

- 线稿：`design/proto-pad-20261129/proto-pad-20261129.html`（单文件，封面已内嵌，双击即开）
- 帧：f1 侧栏常驻（1280×800）· f2 侧栏并入左栏（1280×800）· f3 点 ☰ 之后（840×800）· f4 设置进右栏 · f5 右栏空态 · f6 来源目录 · f7 搜索 · f8 手机形态不变（390×844）
- 截图（不入库，易失）：`/tmp/curator-pad-ref/r1-*.png`（第一轮）、`/tmp/curator-pad-ref/r2-*.png`（第二轮）、`/tmp/curator-pad-ref/compare-r1-r2.png`（并排）

## 待用户选择

**侧栏在 Pad 上放哪**——herdr 没有这一层，没有先例可抄：

- 画法一「侧栏常驻」：宽 Pad 上侧栏常驻最左，与 Mac 三栏同构；窄 Pad（840–1099dp）退回画法二。两种形态都做。
- 画法二「侧栏并入左栏」：只有双栏，侧栏收在左栏 ☰ 里原地切换。一种形态走遍所有宽度。

**用户选择的原话（2026-11-30）：**「两栏，继续」——选**画法二「侧栏并入左栏」**：只有双栏，侧栏收在左栏顶栏的 ☰ 里，点一下左栏原地换成侧栏；一种形态走遍所有不小于 840dp 的窗口。画法一（侧栏常驻）不做。

线稿页里画法一的帧（f1）保留作对照，不实现；f6（来源目录）按画法一画了常驻侧栏，实际实现里左栏顶栏多一个 ☰、没有常驻侧栏，其余相同。

## 与技能默认做法不同之处

- 交付形态是静态对比板，不是「每台可交互」：本稿的目的是把两种侧栏画法并排给人裁决；项目先例 `design/proto-detail-20261123.html` 也是静态帧板。
- 用一小段原生 JS 从数据生成重复的行与卡片（没有用 inline React）：file:// 下双击即开，不需要 Babel。

## 实现（2026-11-30）

按画法二落地，规则写在 `design/DESIGN-MOBILE.md`「Pad 形态」一节（修订 15）。

- 新增 `android/.../ui/pad/`：`PadLayout.kt`（断点策略）、`PadSelection.kt`（换范围后选中项的判定）、`PadState.kt`（双栏界面状态，saveable）、`PadPanes.kt`（左栏的库列表与侧栏）
- 重写 `ui/AppRoot.kt`：手机形态 `PhoneRoot` 基本不变，新增 `PadRoot` 双栏；旧的 `TwoPaneRoot` / `SourceOverlay` 删除
- 标准件：`CardSurface(selected)`、`DetailCoverImage`（限高）、`DetailMaxWidth` / `DetailCoverMaxHeight`；库屏抽出 `SidebarContent` / `LibraryList` 供两种形态共用
- 单测：`PadLayoutTest`（6）、`PadSelectionTest`（4）
- `./build.sh` 全绿（build 52）：门 A 486 用例 0 失败；安卓 11 个测试类全部通过；已装机并重启
- **没有在 Pad 真机上验过**（当时没有连接设备）。安装包：`android/app/build/outputs/apk/debug/app-debug.apk`
