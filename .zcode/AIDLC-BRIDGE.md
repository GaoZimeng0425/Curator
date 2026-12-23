# AI-DLC × ZCode 桥接(非官方)

`.zcode/skills/` 下的 43 个技能是指向 `.claude/skills/` 的符号链接,
让 ZCode 会话原生识别 `/aidlc` 及全部 `/aidlc-*` 命令。

`.zcode/config.json` 把 AI-DLC 的 hooks 拦截层映射到 ZCode 的 hooks 系统
(两者协议兼容:事件名、stdin JSON、exit 2 拦截、Stop 续跑)。

- 引擎本体是 `aidlc` CLI,与 harness 无关;技能只是驱动协议。
- 拦截层映射(9 类事件 → ZCode 的 7 类):
  - 直接映射:PreToolUse、PostToolUse、UserPromptSubmit、SessionStart、Stop
  - `PreCompact validate-state` → SessionStart(matcher: compact)
  - `TaskUpdate sync-workflow-state` → matcher 加 TodoWrite
  - **无对应、已丢弃**:SessionEnd(session-end)、SubagentStop(log-subagent)、
    SubagentStart(deliver-stage-rules,2.12.0 新增;PreToolUse 的 Agent|Task 上已有同一个 hook)
- 已知降级:hook 输出若带 Claude 专有字段(如 hookSpecificOutput),
  ZCode 严格校验会丢弃该次输出(exit 0 不报错,但上下文注入可能不生效);
  拦截/放行语义(exit code 2 与静默 0)已手工验证兼容。
- agent 人格定义在 `.claude/agents/*.md`;ZCode 中由主会话读文件后派发
  general-purpose 子代理代替。
- 更新:`aidlc update` 后重跑 `aidlc config`(会重建 .claude/,符号链接仍有效;
  若新增技能目录需重跑 ln 循环;若 hooks 命令有变需对照
  `.claude/settings.json` 修 `.zcode/config.json`)。
- hooks 依赖 `aidlc` 在 PATH——config 里的命令已带 `PATH` 自愈前缀;
  若从桌面图标启动 ZCode 后 hooks 仍不跑,按 `aidlc doctor` 提示把
  `~/.local/bin` 加入 `/etc/paths.d/`。
