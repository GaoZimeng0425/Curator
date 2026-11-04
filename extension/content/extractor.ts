// Content extractor (EC-5, NFR3.6): runs in the page process via on-demand
// injection (scripting.executeScript) — the popup and the service worker never
// spend main-thread time on parsing. Any failure or empty result is null: the
// capture continues as a link+title item and the popup shows the degraded
// notice (AC5.2.2, 静默降级).

import { Readability } from '@mozilla/readability';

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

/**
 * Readability extraction over a document clone. Returns null when there is no
 * readable body — nav-only pages, error pages, PDFs and every other shape the
 * heuristic rejects.
 */
export function extractArticle(doc: Document): ExtractedPage | null {
  try {
    const article = new Readability(doc).parse();
    const body = article?.textContent?.trim() ?? '';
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
export function findFaviconUrl(doc: Document, baseURI?: string | null): string | null {
  const link = doc.querySelector('link[rel~="icon" i]') as HTMLLinkElement | null;
  const raw = link?.getAttribute('href');
  if (!raw) {
    return null;
  }
  try {
    return new URL(raw, baseURI ?? undefined).href;
  } catch {
    return null;
  }
}
