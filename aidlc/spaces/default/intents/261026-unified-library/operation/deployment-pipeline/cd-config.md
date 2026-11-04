# CD 配置 — u-全意图

> 输入：[ci-config](../../construction/ci-pipeline/ci-config.md)（无 CI 豁免）、[quality-gates](../../construction/ci-pipeline/quality-gates.md)（本地双栈门）、各单元 [infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（本机原生形态/无外部服务/共享资源表）与 [cicd-pipeline](../../construction/u5-design-gallery/infrastructure-design/cicd-pipeline.md)（双栈门执行表——发布前门照抄）。

## 形态声明

无远端 CD——「部署」=**本地打包脚本**（访谈 Q5=X 自定义，team.md `## Deployment` 在案）。`org.md` deploy-on-merge/staging/production 与环境提升矩阵**不适用**（无 staging/production 存在）。

## 发布流水线（build.sh，Deployment Execution 阶段落地执行）

```
前置门（本地双栈门全绿，quality-gates.md）
→ ① xcodebuild archive -scheme Curator -archivePath .build/Curator.xcarchive
→ ② 导出 .app（含嵌入 ShareExtension.appex）
→ ③ codesign（自签 octok-dev；脚本落地时从 project.yml CODE_SIGNING_ALLOWED=NO 拨回真签名——Curator 侧取值自定，不沿用 NemoNotch）
→ ④ hdiutil 打 DMG
→ ⑤ 安装到 /Applications 并重启应用
```

- 版本号=git tag、build 号=commit 数（脚本读取；单架构默认 arm64，可选 x86_64）。
- extension 产物随仓（`extension/.output/` 构建即得，开发者模式加载——不入 DMG，浏览器侧独立装载）。

## 发布前门（照抄 ci-pipeline/quality-gates.md）

本地双栈门全绿（A/A′/A″/B/C/D）+ 启动冒烟（`--curator-dump-stats --curator-autoquit`）。

## 环境提升矩阵

不适用（本机唯一环境；单人=生产审批人）。

## 特性开关

无（第一版范围排除云同步/分享等一切需开关的特性）。
