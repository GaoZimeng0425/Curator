#!/bin/bash
# 打包共享正文提取器（App 离屏 WKWebView 用）：
# 源头 = extractor/content/extractor.ts（Readability+turndown+懒图规则，唯一规格源），
# rolldown 打成 IIFE 落 Curator/Resources/extractor-bundle.js。产物提交进仓库，
# App 构建不依赖 node；改 extractor.ts 后手动重跑本脚本同步。
# （浏览器扩展壳已于 2026-11-22 删除，本包只剩提取引擎。）
set -euo pipefail
cd "$(dirname "$0")/../extractor"
./node_modules/.bin/rolldown app-extractor-entry.ts \
  --format iife \
  --platform browser \
  --minify \
  --file ../Curator/Resources/extractor-bundle.js
