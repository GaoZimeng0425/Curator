# 代码总结 — u7-browser-extension

## 文件清单

**extension/（新建，wxt MV3 独立 npm）**
- 工程配置：`package.json`（wxt+vitest+eslint+prettier+typescript+@mozilla/readability+jsdom；build=`wxt prepare && wxt build && tsc --noEmit`）、`wxt.config.ts`（MV3、权限 activeTab/scripting/storage/contextMenus、host 仅 `http://127.0.0.1:*`）、`tsconfig.json`、`vitest.config.ts`（coverage 阈值 80%、scope=core+content）、`eslint.config.mjs`（含 no-console=error 日志卫生）、`.prettierrc`、`.prettierignore`
- core 纯逻辑：`captureClient.ts`（multipart 构造+2s AbortController（C4 M5）+目的地白名单断言+favicon 唯一豁免条目）、`pairing.ts`（host:port:token 解析容错/GET /health 三态校验/storage 端口注入）、`popupState.ts`（五原因状态机 unpaired/unreachable/unauthorized/serverError/timeout+ariaLive 映射+created/existing 文案+1s 停留）、`typeInference.ts`（u2 规则表 TS 复刻，仅展示、不发送）
- 提取器：`content/extractor.ts`（Readability+3s Promise.race guard+MIN_BODY_CHARS 降级）
- 入口：`background.ts`（右键三入口+按需注入编排）、`extractor.ts`（unlisted IIFE——wxt 0.21 强制 content 入口带 matches，故改 unlisted 经 `scripting.executeScript` 注入）、`popup/`（320×140：标题+favicon data: 形态+类型徽章+Capture；打开即 GET /health 预探三态；aria-live）、`options/`（配对串粘贴→校验→storage 持久；已配对态+重置）
- 测试：`tests/{captureClient,pairing,popupState,typeInference,extractor}.test.ts`（48 用例）

**Swift 侧**
- 新建：`Curator/CaptureChannels/PairTokenStore.swift`（SecRandom 32B 生成一次/0600 原子写/重置原子替换即旧值失效/现读——ChannelDirectoryStore 模式复刻；日志不含 pairToken）、`Curator/Views/ExtensionPairingSection.swift`（@Observable 模型+配对区视图：host:port+配对码展示/一键复制单串/重置确认弹层）
- 修改：`CaptureServer.swift`（双凭据恒定时间比对——主∥pairToken 各自比对任一命中、401 同构不变、runningDirectory 读面、三键搬运）、`CapturePayload.swift`（可选 body/title/favicon additive）、`CaptureService.swift`（applyExtensionMetadata 后置覆盖：body→文章正文、title 扩展侧优先、favicon base64→ImageStoring）、`SettingsView.swift`（配对区+窗高 460）、`CuratorApp.swift`（组合根接 PairTokenStore/ExtensionPairingModel）、`CaptureServerTests.swift`（+4：pairToken 200/401 字节级一致/重置失效/pair.json 0600）、`CaptureServiceTests.swift`（+3：三字段进条目回读/favicon 落盘/无字段零变化）、`ExtensionPairingTests.swift`（6：配对区模型——编排侧并发代理贡献，构建期互锁已协同解决）、`.gitignore`（+4 条目）、`Curator.xcodeproj/`（xcodegen ×2）

## 红绿结果（TDD 双栈）

| 层 | Red | Green |
|---|---|---|
| Swift 数据层 | `cannot find 'PairTokenStore'` / `extra arguments` | 27/27 |
| extension 仓储层 | 模块缺失加载失败 ×2 文件 | 22/22 |
| extension 业务层 | popupState/typeInference 缺失 | 40/40 |
| extension extractor | 模块缺失 | 48/48（favicon 原始 href+碎屑守卫修复后） |
| 前端 UI | UI 本体按计划人验；Swift 编译 EXIT=0 | 238/238 保持绿 |

## 全量结果与覆盖率（四口径）

- **Swift 全量**：`xcodebuild test -enableCodeCoverage YES -resultBundlePath .build/curator-u7.xcresult` → **238/238**（225 基线零削弱 +7 服务器/服务 +6 配对区模型）
- **extension 全量**：`npm test -- --coverage` → **48/48**（5 套件）
- 覆盖率：①**extension 新文件 94.31%**（extractor 85.71/captureClient 98.48/pairing 95.45/popupState 90.9/typeInference 91.66）；②**Swift u7 增量 93.2%**（PairTokenStore 95.35/CaptureServer 92.96/CaptureService 90.40/CapturePayload 100/LibraryItem 96.49；关键函数 authorized 100%）；③**Swift 全 target 71.13%**（存量 Views 零测试缺口）；④extension 全项目口径按设计收敛=①（entrypoints 人验层）
- 四门：swiftformat 0/96、swiftlint **0 error**（48 violations：绝大多数为存量，其中 1-2 条与 u7 增量相关——CaptureServerTests 新增行 :410 一条、CaptureServer 类体扩展触发的 type_body_length 一条，0 serious 门保持）、prettier all matched、eslint 0 error（no-console=error 生效）

## 未执行的测试

- extension UI 本体（popup/options/background DOM）无自动化——纯逻辑 EC-1..5 已全覆盖，UI 属人验层（fd 既定分工）
- **体感验收清单**（人工层，build-and-test 人门呈报勾选）：①Chrome/Edge 加载扩展→Options 粘贴配对串→校验成功；②popup 一键收录 created/existing 两态+右键三入口；③文章页收录正文进库详情可读+提取失败降级提示；④主应用「重置配对」→旧串 401；⑤popup/options 键盘走查

## 与计划的偏差（如实）

1. **ItemDraft 未加字段**：body 已存在、title 非可选、favicon 经 imageFileRef 表达——语义全落在 CapturePayload/CaptureService（计划文字与代码现实差异，无行为缺口）。
2. **.gitignore 加 4 条非 2 条**：另加 `extension/.wxt/`（wxt 生成类型）与 `extension/coverage/`，同为生成物。
3. **dev 依赖增 `typescript-eslint`**：eslint 9 解析 .ts 必需支撑（开发链范畴）。
4. **Step 2 空套件**：vitest 默认无测试即 exit 1，临时 `passWithNoTests` 后随真测试移除。
5. **提取器注入形态**：wxt 0.21 强制 content 入口带 matches → unlisted IIFE `extractor.js` 经 `scripting.executeScript files` 注入（零常驻宽 host 授权语义不变）；纯逻辑仍在计划命名的 `content/extractor.ts`。
6. **图片右键字节读取**：页面上下文 `executeScript func`（页面世界 fetch）——扩展自身 fetch 面保持仅回环+favicon 唯一豁免（NFR7.10 设计推论）。
7. **并发方写入**：`ExtensionPairingTests.swift` 为编排侧并发代理加入（测本单元 ExtensionPairingModel）；一次构建库互锁等待释放后成功。
8. **build 脚本**：`wxt prepare && wxt build && tsc --noEmit`——纯 wxt build 不做类型检查，A′ 门需显式 tsc（infra R-01 的落实）。
9. **磁盘瞬时写满**（DerivedData 全局 44G 非本仓产物）致一次 ENOSPC，系统自清理后恢复。
10. **CaptureServerTests.setUp 增配对 store 注入**：既有用例仅构造参数扩展，断言零改动。
