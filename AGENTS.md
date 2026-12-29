# AGENTS.md — 本仓库工作规则

## 界面改动前（2026-11-29 用户指令）

- **先找规范、再找现成标准件，不自己拼。** 改任何界面前先读 `design/requirements-20261105/requirements.md`（唯一权威；根目录 `DESIGN.md` 已于 2026-11-28 删除），标准件清单在 §5.7。
- 界面上要放一个控件（按钮 / 折叠列表 / tab 与分段切换 / 对话框 / 网格卡片 / 详情浮层…）时，先在仓库里搜同类实现在用的组件：有标准件就用它；标准件被 `private` 锁在某个文件里就抽出来共用，不要复制一份或另起一套。规范没写、仓库也没有的控件，先问用户，不要默认拿系统控件顶上。
- 做完把用到的标准件和新定的口径写回 requirements §5.7 与决策记录（文档与代码在同一个 commit 里对齐）。

## 设计技能 huashu-design（2026-11-29）

- 做设计稿、原型、评审时用 `huashu-design`：真目录在 `.agents/skills/huashu-design/`，`.claude/skills/huashu-design` 是指向它的软链。它不入库（48M，大头是背景音乐与样张图），仓库里只提交锁文件 `skills-lock.json`。
- 新克隆或换机器后，在项目目录跑 `npx skills install` 还原（先看它会做什么可加 `--dry-run`）。

## 每轮改动的验证口径（2026-11-21 用户指令，两次强调）

- **每轮改动后自动执行 `./build.sh`，不需要用户提醒**——这是完整流水线：门 C/D 格式与静态检查 → 门 A 全量单测 + extractor tsc/vitest → Release archive/真签名/DMG → 装 /Applications → 冒烟 → 重启正式实例。build.sh 失败要修到绿才算本轮完成。
- **不允许 `xcodebuild build`**，也不启动 DerivedData 里的 Debug 产物、不为「看效果」额外拉起 Curator 实例（2026-11-24 用户指令）：前者会在 DerivedData 里留下第二份 Debug 产物，每个运行中的实例在 Dock 里各占一格。交付只认 `./build.sh` 装进 `/Applications` 的那一份，用户只看这一份。
- 动了文件/目录结构后先 `xcodegen generate` 再跑 build.sh。
- 格式违规优先用修复模式（`swiftformat Curator CuratorTests ShareExtension`、extractor 里 `npx prettier --write <file>`），修完重跑 build.sh 过门。
- 改 `extractor/content/extractor.ts` 后要重跑 `scripts/build-extractor.sh` 更新 App 内嵌 bundle（浏览器扩展壳已删，2026-11-22；提取引擎独立成 `extractor/` 包）。

## 收尾：直接提交并推送（2026-12-26 用户指令）

用户原话：「以后收尾就直接提交和 push, 不要问我」。

- 一轮改动做完、`./build.sh` 全绿后，直接提交到当前分支并 `git push`，不再问要不要提交；收尾时说一句提交了什么、推到了哪里。
- `./build.sh` 没过、或活只做了一半，不提交、不推送。
- 只加这一轮改的文件，逐个写路径，不用 `git add -A`：工作区里可能有别的工具或别的会话留下的东西。`aidlc/` 的审计流水单独一个 `chore(aidlc)` 提交。提交前看一遍改动里有没有密钥。
- 远端有新提交推不上去时，先 `git pull --rebase`，重跑 `./build.sh` 再推；有冲突就停下来告诉用户。不强推。

## 测试纪律（2026-11-12 用户指令；2026-11-21 修订）

- **不单独主动跑任何测试**——`xcodebuild test`（CuratorTests 单测）与 e2e/UI 测试（CuratorUITests / XCUI）都包括在内；用户明确点名才单独跑。
- **例外：`./build.sh` 的门 A 全量单测随脚本自动运行**——用户 2026-11-21 指令「每次自动执行 build.sh」已把这条授权内化进流水线；门 A 失败照常修到绿。
- **e2e / UI 测试（XCUI）永远只有用户明确点名才跑**，build.sh 门 A 也不含它们。
- 界面效果由用户在检查点眼验，不自测 UI。

> 背景：测试宿主曾是未签名 Debug 构建，单独跑单测会触发「文稿」文件夹的系统授权弹窗，且历史上自行跑测试产生过环境红绿噪音；build.sh 流水线内的门 A 是用户指定的固定口径，不在此列。

## 共用工具包 `.kit/`

- 签名、装机、提交检查和 AI 护栏来自 `macos-playbook/kit`,各 Mac 项目共用。不在这里手改,用那边的 `kit.sh sync` 更新;本项目的差异写在 `kit.conf`。
- 签名只走 `.kit/sign.sh`(统一的苹果开发证书);装机仍由 `build.sh` 自己做,它要避开 `Curator --mcp` 进程。
