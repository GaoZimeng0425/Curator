# CD 配置 — bilibili-capture

> 输入：[ci-config](../../construction/ci-pipeline/ci-config.md)（无 CI 豁免、本地双栈门）与 [quality-gates](../../construction/ci-pipeline/quality-gates.md)（合并前五门+发布前门）——本意图三单元（u1 收录管线 / u2 呈现 / u3 播放器）均为纯 app-target 功能面，**零新增基础设施**（无单元级 infrastructure-design：未动 target、依赖、外部服务；既有管线原样承接），按阶段规则「只对存在的证据设计，不发明缺失工件」。

## 形态声明

无远端 CD——「部署」=**本地打包脚本**（实践访谈 Q5=X 自定义，team.md `## Deployment` 在案，与上一意图同口径）。`org.md` deploy-on-merge/staging/production 与环境提升矩阵**不适用**（无 staging/production 存在；仓库无远端 CI/CD 配置）。

## 发布流水线（build.sh，既有落地，本意图零改动）

```
发布前门（本地双栈门默认必跑，quality-gates.md；--skip-gates 仅限冒烟/调试，正式发布禁止）
→ ① xcodebuild archive（Release，CODE_SIGNING_ALLOWED=NO 无签名编译）
→ ② 导出 .app（含嵌入 ShareExtension.appex）
→ ③ codesign（自签 octok-dev；.appex 先签、主 app 后签，--deep --strict 校验）
→ ④ hdiutil 打 DMG（keep-last 轮换）
→ ⑤ 安装 /Applications（recreate，结束旧进程不误杀 --mcp 转发）
→ 冒烟自检（--curator-dump-stats --curator-autoquit，退出码 0 为过）→ 重启正式实例
```

- 版本取值：版本=最后一个 git tag（无 tag 回退 0.1.0）、build 号=commit 数（team.md `## Deployment` 既有口径，本意图未改）。
- 本意图验证现状：`--skip-gates` 冒烟口径 exit 0 ×3（三单元检查点，含用户真实收录一条 B 站视频，冒烟统计「视频：1」）；正式发布须全门（门 A 将首次全量执行本意图 55 新用例）。
- extension 产物随仓，不入 DMG——本意图零触碰 extension，无新增装载动作。

## 环境提升矩阵

不适用（本机即唯一环境；单人=生产审批人）。

## 特性开关

无——B 站收录为默认内建行为（MetadataFetcher 分支+判重内生生效，无开关面），用户已真实使用；不引入任何渐进发布机制（发明即过度设计）。
