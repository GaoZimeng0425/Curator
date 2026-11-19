# Bolt 计划 — bilibili-capture

上游输入:requirements.md(DoD 判据)、components.md(单元内组件归属)、unit-of-work.md 与 unit-of-work-dependency.md(DAG 与单元定义)、stories.md(演示流)、contract-summary.md(契约 C1-C3)。

Bolt = 一次完整的构建交付轮(走完相应 Construction 阶段,结束时产出能跑的东西)。本计划 2 发。

## Bolt 1 — 收录管线走通骨架(u1)

- **Units**:u1-bilibili-capture-pipeline
- **标记**:**走通骨架**(walking skeleton——先把最小的一条端到端链路跑通,证明各环节连得起来,再铺功能)
- **DoD**:任一入口收 b23/BV 链接 → `_inbox` 条目为 canonical BV 地址、title/cover/duration/author/description 齐;同视频换链接再收 → 判重 existing;番剧/直播走通用路径;-404 拒收;契约测试同批交付(不自行执行);`xcodegen generate`+`xcodebuild build` 过。
- **置信假设**:B 站公开接口在真实收录路径上可用且字段形状与契约 C3 一致;canonical 二次判重不误伤存量 id。
- **预期演示**:快捷面板粘一条真实 b23 短链,收下;换 BV 长链再收,提示已存在;网格里封面已可见(既有 cover 渲染)。
- **验收命令(人批)**:build.sh 装好后 `--curator-dump-stats --curator-autoquit` 冒烟(退出码 0),随后用户眼验演示流。

## Bolt 2 — 呈现与回看(u2+u3)

- **Units**:u2-video-presentation、u3-inline-player(顺序执行:先 u2 后 u3,规避 Design.swift 并行触碰)
- **DoD**:网格卡时长角标(图成功+有 duration 才显示);详情 meta 行 UP 主/时长;详情页播放区三态(封面→点击站内播放→不可用回退「在 B 站打开」);Esc/切条目停播卸载;存量条目兼容(AC4.2.x);token 全进 Design.swift;编译过+用户眼验。
- **置信假设**:player.bilibili.com 嵌入对普通视频可播且外链拦截策略在播放器内成立(降级路径兜底)。
- **预期演示**:打开视频条目详情 → 点播放键站内观看 → Esc 收浮层停播;角标与 meta 行随字段出现。

(单元 DAG 与运行批次由 unit-of-work-dependency.md 机读块决定;本计划是经济顺序。)
