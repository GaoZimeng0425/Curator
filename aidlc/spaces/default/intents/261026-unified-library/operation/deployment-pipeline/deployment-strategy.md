# 部署策略 — u-全意图

## 策略：本地直接安装（recreate）

- 单机单人应用：新版 DMG 安装即完全替换旧版（无并行版本、无流量切分——blue/green/canary/rolling 均不适用）。
- 数据安全：应用数据（SwiftData 容器+图片库目录）在 /Applications 之外（~/Library），替换 .app 不触碰数据；首启迁移幂等可重试（u6 FR6.2）。
- 触发：本人运行 `./build.sh`（发布即审批）。

## 安装后冒烟

1. 启动自检：`Curator.app/Contents/MacOS/Curator --curator-dump-stats --curator-autoquit`（退出码 0+统计输出=健康）。
2. 五项体感验收（build-and-test 门交接：帧率×2/面板唤起/extension 全链/真实迁移——安装后一并人验）。

## 前置条件

- 真签名环境：打包脚本需处理 `CODE_SIGNING_ALLOWED` 拨回与 octok-dev 证书可用性（u3 裁决背景：Xcode 27 对 App Group entitlement 索要 profile；本机打包走自签路径时如遇同阻，按脚本内注释的降级选项处理）。
