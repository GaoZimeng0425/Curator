// App 侧提取入口（Curator macOS 离屏 WKWebView 用）：
// 与浏览器扩展共用同一份提取源（content/extractor.ts），由 scripts/build-extractor.sh
// 打成 IIFE 塞进页面执行——扩展与 App 一个提取引擎，微信懒图等修正天然同步。
// 注意：此处必须是【同步】入口——evaluateJavaScript 桥接不了 Promise 对象
// （实测报 "result of an unsupported type"，2026-11-21），Readability/turndown
// 本就是同步计算，超时保护由 Swift 侧总预算竞速承担。
// 此文件在 entrypoints/ 之外，WXT 不会把它当扩展入口收编。

import { extractArticle } from "./content/extractor";

declare global {
  interface Window {
    __curatorExtractArticle?: () => string | null;
  }
}

window.__curatorExtractArticle = () => {
  const page = extractArticle(document);
  return page === null ? null : JSON.stringify(page);
};
