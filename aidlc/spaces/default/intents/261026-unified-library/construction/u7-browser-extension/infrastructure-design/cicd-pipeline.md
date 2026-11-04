# 交付流水线设计 — u7-browser-extension

> 输入：[性能设计 performance-design](../nfr-design/performance-design.md)、[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)。Swift 四门沿用已批口径；本文件落 **双栈门**与 u7 特有内容。

## U7 的质量门执行（双栈）

| 门 | 内容 |
|---|---|
| A 全量测试 | **Swift 侧**：`xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 225 + u7 Swift 扩展用例，零削弱）；**extension 侧**：`cd extension && npm test`（vitest 全绿，含 coverage 报告） |
| A′ 构建 | **extension 构建**：`cd extension && npm run build`（wxt 编译+TS 类型检查通过——类型错误在门内暴露而非装载时） |
| B 覆盖率 ≥80%（目标） | 双口径呈报：extension 新文件行覆盖（vitest --coverage）+ Swift u7 增量（xccov）；口径之争留 build-and-test |
| C 格式 | `swiftformat --lint`（Swift）+ `npx prettier --check .`（extension，局部配置） |
| D 静态检查 | `swiftlint` 0 error（Swift）+ `npx eslint .` 0 error（extension） |

## 本单元测试命令（scoped）

- Swift Runner 验证：`xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureServerTests`（既有绿）
- Swift 扩展套件：CaptureServerTests（+pairToken 用例）与 CaptureServiceTests（+C2 增补用例）随全量跑
- extension：`cd extension && npm test`（vitest 五套：popupState/captureClient/pairing/typeInference/extractor）
- **体感验收清单**（人工层）：①Chrome/Edge 加载扩展→Options 粘贴配对串→校验成功；②popup 一键收录（created/existing 两态）+右键三入口；③文章页收录正文进库可读+提取失败降级；④重置配对→旧串 401；⑤键盘走查 popup/options。

## 构建与装载

- extension 构建：`cd extension && npm install && npm run build`（wxt → extension/.output）；.gitignore 新增 `extension/node_modules/` 与 `extension/.output/` 两条目（当前 .gitignore 无此两条——实现计划落盘，`extension/` 前缀锚定防误伤）。
- 装载：开发者模式「加载已解压」指向 `.output/chrome-mv3`（发布流程属 Operation 阶段打包脚本范畴）。

## 与后续阶段衔接

- build-and-test 执行双栈门并呈报体感清单与双口径覆盖率；ci-pipeline 按「无 CI」豁免记录。
