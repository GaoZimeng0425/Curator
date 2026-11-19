# Build and Test 总结 — bilibili-capture

## 交付状态

三单元(u1 收录管线/u2 呈现层/u3 内嵌播放器)全部:设计→评审(对抗,含修复轮回)→代码→评审(对抗,含修复轮回)→真机验证(build.sh exit 0)→检查点批准。**功能完整、构建绿、冒烟过、用户已真实使用(收录一条 B 站视频)**。

## 关键数字

- 新增/修改源文件:6 新 + 5 改(BilibiliVideoLink/MetadataFetcher 扩展/WikiCaptureService/WikiItem/FrontmatterCodec/WikiGridCard/WikiDetailView/Design/AgentManual)+ 4 测试文件
- 新增契约用例:55(Swift);存量 306 未触碰
- 对抗评审:功能设计 3 单元 ×2 轮 / NFR 3 单元 / 代码 3 单元(2 轮修复轮回含 1 个 Major 并发竞争、1 个 Major 生产环境短链 bug——均修死并复验)
- 验证:BUILD SUCCEEDED + build.sh --skip-gates exit 0 ×3

## 测试执行口径(如实)

按团队测试契约(用户 2026-11-12 AGENTS.md 亲写、2026-11-18 实践发现重申):测试**写而在场**(build-for-testing 编译验证),执行收口 build.sh 发布门/用户点名。本阶段零测试执行——这不是缺口,是团队裁定的双层口径(编写照契约纪律、执行收口发布门)。

## 遗留眼验点(用户检查点)

u3 的 9 项眼验清单(code-summary.md):站内播放/Esc 停播/导航拦截/超时回退/拒绝页实测(A3 信号集校准输入)/浅色模式压暗可读性。
