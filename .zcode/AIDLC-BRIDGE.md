# AI-DLC × ZCode 桥接(非官方)

`.zcode/skills/` 下的 42 个技能是指向 `.claude/skills/` 的符号链接,
让 ZCode 会话原生识别 `/aidlc` 及全部 `/aidlc-*` 命令。

- 引擎本体是 `aidlc` CLI,与 harness 无关;技能只是驱动协议。
- 桥接仅复制了技能层。Claude Code 的 hooks(`.claude/settings.json` 里的
  guard-tool-call / deliver-stage-rules / Stop 续跑提示等)在 ZCode 中不生效,
  门禁与流程约束由模型按技能协议自觉执行——用 Claude Code 跑同一工作流时
  强制力更强,行为差异优先以 Claude Code 为准。
- agent 人格定义在 `.claude/agents/*.md`;ZCode 中由主会话读文件后派发
  general-purpose 子代理代替。
- 更新:`aidlc update` 后重跑 `aidlc config`(会重建 .claude/,符号链接仍有效;
  若新增技能目录需重跑上面的 ln 循环)。
