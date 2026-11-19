# 集成测试指令 — bilibili-capture

## 口径(测试契约 custom / AGENTS.md 2026-11-12)

集成级验证 = 真机端到端(收录真实 B 站链接 → 条目完整 → 网格呈现 → 详情回看),由用户检查点眼验 + 构造验证命令 `./build.sh --skip-gates`(含冒烟自检,退出码 0)承载——**不是 XCTest 集成套件**。

## 已执行佐证

- u1 骨架检查点:`./build.sh --skip-gates` exit 0(2026-11-19 10:37);用户真实收录一条 B 站视频成功(冒烟统计 视频:1)。
- u2/u3 单元检查点:同命令 exit 0(2026-11-19 12:45 / 14:47)。

## 眼验清单(用户,按 code-summary 各单元)

u1:收 b23→条目完整+判重;u2:角标/meta 行;u3:点播放键站内播放/Esc 停播/不可用回退。

## XCTest 级

无独立集成测试文件(跨单元边界即收录链路,由 u1 的 WikiCaptureServiceBilibiliTests 桩测承载);执行收口 build.sh 门 A 或用户点名。
