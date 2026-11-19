# Deployment Execution 问题 — bilibili-capture

> 输入：[cd-config](../deployment-pipeline/cd-config.md)、[deployment-strategy](../deployment-pipeline/deployment-strategy.md)、[environment-inventory](../environment-provisioning/environment-inventory.md)、[build-test-results](../../construction/build-and-test/test-results.md)。预检（Step 2 模板问）：迁移=无（零 schema/零 id 派生变更）、依赖服务=无（单机应用，出网面仅 bilibili API）、部署窗口=单人自定——唯一真实待决项是**正式发布时机**（下）。

## 问题清单

- **Q1 发布时机（唯一真实决策，2026-11-19 已亲答）**：功能代码尚未 commit（全部在 main 工作区）；当前机器上运行的 app 已含 B 站功能（三次冒烟安装，用户真实收录一条视频）。是否现在执行正式发布（先按团队实践落 squash 单提交 → `./build.sh` 全门：门 C/D/A/A′/A″——门 A 将首次全量执行含 55 新例的全套测试 → 打包安装重启），还是先完成 u3 九项眼验后由用户自行择时发布？

## 预检映射（模板问 → 本机口径）

- 前置检查全过？——是（environment-provisioning 验证矩阵 10/10，冒烟 exit 0 ×3）。
- 数据库迁移？——无（文件树事实源，零 schema 变更；增量 frontmatter 键）。
- 依赖服务健康？——无依赖服务（单机；bilibili view API 实测可达）。
- 部署窗口？——单人单机，无窗口约束；发布即审批。
