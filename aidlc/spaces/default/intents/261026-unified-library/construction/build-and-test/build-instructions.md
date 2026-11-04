# 构建说明 — build-and-test

## 依赖安装

- Swift 侧：零手动安装（SPM 依赖 Kingfisher/Pulse 由 Xcode 自动解析；系统框架 Network/AppKit/Security/UniformTypeIdentifiers）。
- extension 侧：`cd extension && npm install`（首次；node_modules 已 gitignore）。

## 环境设置

- macOS 15+ / Xcode（arm64）；无环境变量；无本地服务依赖（回环测试自带）。
- 工程生成物已就位（`project.yml` → xcodegen 已重生成；若 pbxproj 缺新文件跑 `xcodegen generate`）。

## 构建命令

```bash
xcodebuild build -scheme Curator -quiet
cd extension && npm run build
```

（extension build = `wxt prepare && wxt build && tsc --noEmit`——含 TS 类型检查，A′ 门）

## 构建验证

- Swift：退出码 0；两 target（主应用+ShareExtension）编译通过。
- extension：退出码 0；`extension/.output/chrome-mv3/` 产物生成；tsc 零类型错误。

## 常见问题

- pbxproj 未收录新文件 → 跑 `xcodegen generate`（ALWAYS 规则）。
- Xcode 27 签名索要 provisioning profile → `project.yml` 已设 `CODE_SIGNING_ALLOWED: "NO"`（u3 裁决在案），勿改回。
- npm 网络安装失败 → 重试 `npm install`；node_modules 局部于 extension/。
