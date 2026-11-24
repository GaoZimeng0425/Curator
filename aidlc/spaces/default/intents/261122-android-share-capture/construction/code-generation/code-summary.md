# Code Summary — Android 分享收录 + 手机分类

> 零单元（express）一次性迭代：实现由开发者子代理按已批计划执行（原 11 步 + 增补批次 Step 12-18 全勾），编排器汇总。测试**写而不执行**（团队裁定），执行收口 build.sh 门 A/门 B / 用户点名。

## 文件清单

**Mac 新建（2）**
- `Curator/CaptureChannels/CaptureRequestPipeline.swift` — 共享收录请求管线（定形→destDir 校验→5s 预算竞速→outcome/500）；5s 常量与响应体唯一事实源
- `CuratorTests/RemoteReadWriteFaceTests.swift` — 写面契约用例 11 条（见下）

**Mac 修改（9）**
- `Curator/CaptureChannels/CaptureServer.swift` — orchestrate 委托共享管线，回环行为逐字节不变
- `Curator/Capture/CapturePayload.swift` — C2 契约增可选 `destDir`（回环从不携带）
- `Curator/CaptureChannels/MultipartParser.swift` — `CapturePayloadWire` 增 `destDir: String?`（前向兼容）
- `Curator/Wiki/WikiCaptureService.swift` — 落盘点 `payload.destDir ?? "_inbox"`；既有通道零变化
- `Curator/RemoteRead/RemoteReadRouter.swift` — `.capture`/`.move` 两路由；POST 仅认两写路由
- `Curator/RemoteRead/RemoteReadEngine.swift` — POST 收体（multipart 闸门 10MB+1MB+4KB / move JSON 1MB，先回 413 再断连）；通道头缺失与错 token 同份 401；head→body 两阶段状态机
- `Curator/RemoteRead/RemoteReadModels.swift` — `MoveRequest`/`MoveResult` DTO
- `Curator/RemoteRead/RemoteReadServer.swift` — init 增 `submitter`（缺省 nil=只读，存量测试零改动）与 `logger`；两写端点编排
- `Curator/App/CuratorApp.swift` — 组合根注入 `WikiCaptureService(defaultSource: .share)`
- `Curator/Views/SettingsPanes.swift` + `Curator/Views/SettingsView.swift` — 设置页文案改「允许远程访问（浏览 / 收录 / 移动）」口径（仅 copy）
- `CuratorTests/RemoteReadTests.swift` — 契约升级：POST 钉桩改「仅限两写路由」，GET 钉桩原样

**Android 新建（7）/ 修改（6）**
- 新建 `data/ShareContentMapper.kt`（纯函数映射，URL > 图片 > 文本）、`ui/share/ShareActivity.kt` + `SharePanel.kt`（分享面板）、`ui/common/DirectoryPicker.kt`（共用目录选择器）
- 修改 `data/Dto.kt`（4 个写面 DTO）、`data/ReadApi.kt`（@Multipart capture + @POST move，均 X-Curator: 1）、`data/LibraryRepository.kt`（submitCapture/moveTo）、`ui/detail/DetailScreen.kt` + `AppViewModel.kt`（「移动到…」+ 即时更新）、`AndroidManifest.xml`（ShareActivity，仅 ACTION_SEND）
- 测试：`ShareContentMapperTest.kt`（5 用例）+ `DtoWriteFaceTest.kt`（4 用例）+ `capture-outcome.json`/`move-result.json` fixture

## 关键实现决策

1. **destDir 单次落盘**（补充裁定 1）：payload 可选字段直落指定目录，不采用 capture→move 两步组合——单写者一次落盘、判重 existing 语义不歧义；回环面不带字段故「逐字节不变」由新测试钉住。
2. **共享管线纯编排**：`CaptureRequestPipeline.orchestrate` 零 socket，回环与写面消费同一份，响应字节同形。
3. **move 判序逐字对齐 MCP**（id 形状→destDir 非空→404→`WikiLibrary.move`）；唯一超出实测 MCP 处：绝对路径显式 400（代码注释注明依据 FR2.2）。
4. **注入缝向后兼容**：`RemoteReadServer` 的 `submitter` 缺省 nil，存量 RemoteReadTests 构造零改动。
5. **写面准入三重**：token（恒定时间，先于路由）+ `X-Curator: 1` 通道头（两写路由）+ 体积闸门；401 全部同构字节。

## 测试覆盖

- 新增契约用例：Swift 11 + Kotlin 9 = **20 条，全部写而不执行**。
  - 不执行原因：团队裁定（AGENTS.md 2026-11-12 / project.md NEVER「用户不点名不跑测试」）；执行出口 = 用户点名或 build.sh 门 A（精确命令在 unit-test-instructions.md）。
- 存量套件影响：`RemoteReadTests` 一处钉桩升级（POST 白名单化，经批准的行为变更）；其余存量用例语义不动。

## 与计划的偏差

- 无实质偏差；四条编排器补充裁定（destDir 链路 / move 通道头 / 设置页文案 / manifest 收窄为 ACTION_SEND）已作为计划注记并入 Steps 3/4/5/8 并全部落实。
- 已知瑕疵（不阻塞）：① 新测试文件触发 swiftlint type_body_length warning（既有文件同款，门 D 阈值未动）；② 分享面板 OkHttp 默认超时（connect/read 各 10s）可能略超服务端 5s 硬预算——服务端 500 兜底、端侧如实呈现，严格对齐留后续。

## 增补批次（Step 12-18 · 2026-11-23，FR4/FR5/FR6）

### 文件清单

**Mac 修改（3）/ 新建（1）**
- `Curator/RemoteRead/RemoteReadRouter.swift` — `.items` 路由增 `filter`（ItemFilter：tag/starred/status，非法值忽略该键）；新 `.tags` 路由
- `Curator/RemoteRead/RemoteReadModels.swift` — `TagsResponse`/`TagCount` DTO + `tagCounts` 纯聚合（count 降序、同数字典序）
- `Curator/RemoteRead/RemoteReadServer.swift` — `respondItems` 先过滤后分页（total=过滤后计数）；`respondTags` 第六 GET 端点
- 新建 `CuratorTests/RemoteReadBrowseFaceTests.swift` — 浏览维度契约 8 用例（过滤命中/空结果/starred 双向/status 枚举/非法值忽略/dir+tag+分页叠乘/tags 计数降序/空库聚合）；`RemoteReadTests` 路由钉桩同步 `.items(filter: nil)` 形状

**Android 修改（8）**
- `data/Dto.kt` — `TagsResponse`/`TagCount`（与服务端逐字段同名）
- `data/ReadApi.kt` — `items` 增 `tag`/`starred`/`status` 可空 query（null=不带键）；`tags()` 端点
- `data/LibraryRepository.kt` — `items` 过滤参数透传 + `tags()`
- `ui/AppViewModel.kt` — `BrowseFilter`（Directory/Tag/Starred/Status 互斥，替代裸 currentDir）+ `tagsState` + `refreshing`/`refresh()`（过滤快照竞态丢弃）；`filter.title`/`statusTitleOf` 展示纯函数；CGNAT 定点错误文案
- `ui/library/LibraryScreen.kt` — 抽屉单滚动列（目录段 + 「浏览」段：星标/状态四段彩点/标签计数行）；标题显示过滤态 + ✕ 清除；时间分节 stickyHeader（今天/昨天/本周/更早，11sp T3）；PullToRefreshBox 下拉刷新；首屏 4 行 Surf 色骨架卡
- `ui/detail/DetailScreen.kt` — 顶部 16:9 头图（本地 image 优先/cover 兜底，onState Error 静默收起不占位）
- `ui/AppRoot.kt` — TwoPaneRoot `BoxWithConstraints`：≥680dp 双栏（左栏 `widthIn(min=320dp)`+weight(0.42)、右栏 weight(1f) 吃剩余），窄窗回退 PhoneRoot
- `AndroidManifest.xml` — FR6.2 收紧取舍注释（代码级 CGNAT 强制替代 XML 网段白名单）
- `data/ConnectionPayload.kt` — host 必须 ∈ 100.64.0.0–100.127.255.255（点分四段严格校验：拒前导零/越界/非 IPv4）；`hostOutsideTailnet` 定点提示
- `build.sh` — 门 B（门 A″ 后）：JAVA_HOME 注入 + `:app:assembleDebug :app:testDebugUnitTest`，日志 `.build/gate-android.log`，失败 die；头部门清单更新
- 测试：`ConnectionPayloadTest` 增 4 用例（段上下界/段外拒绝/坏形状/hostOutsideTailnet 定点）

### 增补批次关键决策

1. **明文收紧落点（编排裁定如实记录）**：Android networkSecurityConfig 不支持 CIDR 网段，「只放行 100.64.0.0/10」无法用静态 XML 表达——改代码级强制（ConnectionPayload.parse 校验 host，范围外拒绝配对），全局 usesCleartextTraffic 保留（配对准入已把明文 http 锁死在 tailnet host；原文页 WebView 直访不受影响）。Manifest 注释与本节双留痕。
2. **过滤与既有面正交**：GET 五端点形状零变化——过滤是纯新增查询参数（非法值忽略该键不整条拒，宽松读面语义）；`total` 语义升级为「过滤后全集计数」（与既有「目录过滤后计数」同构）。
3. **BrowseFilter 互斥模型**：目录/标签/星标/状态四维互斥（Android UI 口径），服务端虽支持 dir+tag 叠乘但端侧不暴露组合——保住「一键切维度」的浏览心智；清除=回 Directory(null)「全部」。
4. **refresh 竞态防护**：下拉刷新不清列表（区别首屏 Loading），以请求时 filter 快照比对丢弃过期响应；刷新失败保留现列表。
5. **窄窗回退策略（FR5.5）**：BoxWithConstraints <680dp 回退手机单栏（窗口分屏/缩小场景）；双栏内左栏 widthIn(min=320dp) 与 weight 并用，右栏 weight(1f) 自动收缩。

### 增补批次测试覆盖

- 新增契约用例：Swift 8（RemoteReadBrowseFaceTests）+ Kotlin 4（ConnectionPayloadTest 增补）= **12 条，写而不执行**（出口=用户点名或 build.sh 门 A/门 B）。
- 存量影响：`RemoteReadTests.testRouteDispatch` 两处 `.items` 钉桩升级为带 `filter: nil`（既有语义不动，形状随 Route 联动）；其余存量用例零改动。

### 增补批次验证（编译口径，未执行任何测试）

- Mac：`xcodegen generate` + `xcodebuild build`（Debug）BUILD SUCCEEDED + `build-for-testing` TEST BUILD SUCCEEDED
- Android：`./gradlew :app:compileDebugKotlin :app:compileDebugUnitTestKotlin` BUILD SUCCESSFUL
- `build.sh` 经 `bash -n` 语法校验（门 B 未随本轮执行——build.sh 全量是下一阶段收口）
