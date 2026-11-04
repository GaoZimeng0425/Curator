# 冒烟测试结果 — u-全意图

> 输入：[deployment-strategy](../deployment-pipeline/deployment-strategy.md)（安装后冒烟口径：启动自检退出码 0+统计输出=健康）、[cd-config](../deployment-pipeline/cd-config.md)（发布前门含启动冒烟）、[environment-inventory](../environment-provisioning/environment-inventory.md)、[test-results](../../construction/build-and-test/test-results.md)。冒烟对象=**已安装的** `/Applications/Curator.app`（非构建产物目录），2026-11-01 14:07 真跑。

## 冒烟通道

`/Applications/Curator.app/Contents/MacOS/Curator --curator-dump-stats --curator-autoquit`（build.sh 第 ⑤ 步后自动执行；完整输出 `.build/smoke.log`）

## 结果

| 检查项 | 结果 | 证据 |
|---|---|---|
| 退出码 | **0** | build.sh 对冒烟退出码硬门（非 0 即 die） |
| 统计输出 | 有 | `条目 5 条 / 状态 mark 1 条`；五类各 1（产品/技术栈/设计图/文章/视频）——audit 铺场样本注入的五类端到端数据在位 |
| 数据层健康 | 正常 | 五类条目计数与注入样本一致；SwiftData 读通 |
| 迁移位 | `迁移完成:false` | 本机无旧库可迁（正常空态）；真实旧库迁移验收=体感⑤（待本人带真实旧库验） |
| 自动退出 | 是（`--curator-autoquit`） | 进程自退，无残留 |

## 判定

**PASS**——部署后应用可启动、数据层可读、自检通道全通。与 deployment-strategy 定义的健康口径（退出码 0+统计输出）一致；五项体感验收（人手通道）不在本冒烟范围，状态=待本人验收。
