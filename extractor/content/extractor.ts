// Content extractor (EC-5, NFR3.6): runs in the page process via on-demand
// injection (scripting.executeScript) — the popup and the service worker never
// spend main-thread time on parsing. Any failure or empty result is null: the
// capture continues as a link+title item and the popup shows the degraded
// notice (AC5.2.2, 静默降级).

import { Readability } from "@mozilla/readability";
import TurndownService from "turndown";

/** The guard window: at 3s the submit leaves without a body (performance design). */
export const EXTRACTION_GUARD_MS = 3000;

export interface ExtractedPage {
  title: string | null;
  body: string | null;
  faviconUrl: string | null;
}

/**
 * Race extraction against the guard. Both a slow extraction and a failed one
 * resolve to null — degradation is a value, not an exception, so callers
 * submit without a body instead of blocking the capture flow.
 */
export async function withExtractionGuard<T>(
  work: Promise<T>,
  timeoutMs: number = EXTRACTION_GUARD_MS,
): Promise<T | null> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<null>((resolve) => {
    timer = setTimeout(() => resolve(null), timeoutMs);
  });
  try {
    return await Promise.race([work.catch(() => null), timeout]);
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Readability rejects no-candidate documents, but an app-shell page still
 * yields nav crumbs ("Home Archive About") as its "best" content. Crumbs that
 * short are not a body — shipping them as 正文 would pollute the library, so
 * anything under this threshold degrades to the link+title form.
 */
export const MIN_BODY_CHARS = 64;

// HTML → Markdown(2026-11-20:正文此前发 Readability 的 textContent 纯文本,
// 微信 <section> 汤压成一堵墙,段落/列表/标题全丢——改发 markdown).
const turndown = new TurndownService({
  headingStyle: "atx",
  codeBlockStyle: "fenced",
  bulletListMarker: "-",
});

// 下划线不转义(2026-11-21):turndown 默认把正文里的 `_` 转成 `\_`(保守防误强调),
// 库里正文以下划线技术词/常量为主,转义噪音更伤可读性——复刻默认转义表、
// 仅去掉 `_` 一条。改本文件后记得重跑 scripts/build-extractor.sh 同步 App 侧 bundle.
const markdownEscapesWithoutUnderscore: [RegExp, string][] = [
  [/\\/g, "\\\\"],
  [/\*/g, "\\*"],
  [/^-/g, "\\-"],
  [/^\+ /g, "\\+ "],
  [/^(=+)/g, "\\$1"],
  [/^(#{1,6}) /g, "\\$1 "],
  [/`/g, "\\`"],
  [/^~~~/g, "\\~~~"],
  [/\[/g, "\\["],
  [/\]/g, "\\]"],
  [/^>/g, "\\>"],
  [/^(\d+)\. /g, "$1\\. "],
];
(turndown as { escape: (text: string) => string }).escape = (text: string) =>
  markdownEscapesWithoutUnderscore.reduce(
    (acc, [pattern, replacement]) => acc.replace(pattern, replacement),
    text,
  );

// 微信等站点的 <img> 懒加载:真实地址在 data-src,src 是占位——
// 默认规则只读 src,不处理会丢全部图片.
turndown.addRule("lazyImages", {
  filter: "img",
  replacement: (_content, node) => {
    const img = node as HTMLImageElement;
    const src = img.getAttribute("data-src") || img.getAttribute("src") || "";
    const alt = img.getAttribute("alt") || "";
    return src ? `![${alt}](${src})` : "";
  },
});

// 列表标记单空格(2026-11-21):内置 listItem 规则把无序列表固定成 "-   "(与有序
// "1.  " 做 4 列对齐),库内口径与回归钉均为 "- " / "1. "——同名覆写,缩进与换行
// 行为照抄内置实现.
turndown.addRule("listItem", {
  filter: "li",
  replacement: (content, node, options) => {
    let prefix = options.bulletListMarker + " ";
    // parentNode 的 DOM 类型面（ParentNode）没有 getAttribute——li 的父节点必是列表元素
    const parent = node.parentNode as HTMLElement | null;
    if (parent?.nodeName === "OL") {
      const start = parent.getAttribute("start");
      const index = Array.prototype.indexOf.call(parent.children, node);
      prefix = `${start ? Number(start) + index : index + 1}. `;
    }
    const isParagraph = /\n$/.test(content);
    let itemBody =
      content.replace(/^\n+|\n+$/g, "") + (isParagraph ? "\n" : "");
    itemBody = itemBody.replace(/\n/gm, "\n" + " ".repeat(prefix.length));
    return prefix + itemBody + (node.nextSibling ? "\n" : "");
  },
});

/**
 * Readability extraction over a document clone. Returns null when there is no
 * readable body — nav-only pages, error pages, PDFs and every other shape the
 * heuristic rejects. The body is markdown (structure-preserving), not plain
 * text.
 */
export function extractArticle(doc: Document): ExtractedPage | null {
  try {
    // Readability.parse() MUTATES the document it is given (removes nodes,
    // strips elements as it cleans). The live page must never be touched:
    // parse runs over a full deep clone (2026-11-20 修复——此前漏 clone,
    // 用户点收录后 GitHub README 被当场清空,页面可见地被改写).
    const clone = doc.cloneNode(true) as Document;
    const article = new Readability(clone).parse();
    const body = article?.content
      ? turndown.turndown(article.content).trim()
      : "";
    if (!article || body.length < MIN_BODY_CHARS) {
      return null;
    }
    return {
      title: article.title?.trim() || null,
      body,
      faviconUrl: findFaviconUrl(doc, doc.baseURI),
    };
  } catch {
    return null;
  }
}

/**
 * First icon-declaring link wins, resolved absolute against the page base.
 * Reads the raw attribute — DOM `href` is pre-resolved against the (possibly
 * wrong) document base in detached documents. The icon itself is only fetched
 * later (as the single exempted fetch) by whoever owns the popup UI.
 */
export function findFaviconUrl(
  doc: Document,
  baseURI?: string | null,
): string | null {
  const link = doc.querySelector(
    'link[rel~="icon" i]',
  ) as HTMLLinkElement | null;
  const raw = link?.getAttribute("href");
  if (!raw) {
    return null;
  }
  try {
    return new URL(raw, baseURI ?? undefined).href;
  } catch {
    return null;
  }
}
