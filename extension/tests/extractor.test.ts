import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  EXTRACTION_GUARD_MS,
  extractArticle,
  findFaviconUrl,
  withExtractionGuard,
  type ExtractedPage,
} from '../content/extractor';

const ARTICLE_HTML = `<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <title>设计系统的哲学 — Example Weekly</title>
  <link rel="icon" href="/favicon.ico">
</head>
<body>
  <nav>Home Archive About Contact</nav>
  <article>
    <h1>设计系统的哲学</h1>
    <p>第一段：设计系统不是组件清单，而是团队共享语言的契约。SENTINEL_FIRST_PARAGRAPH。</p>
    <p>第二段：一致的间距与视觉层级让团队在规模放大时仍然保持速度。SENTINEL_SECOND。</p>
    <p>第三段：文档与代码同源，可运行的示例就是最好的测试。SENTINEL_THIRD。</p>
    <p>第四段：设计系统的维护成本必须显性化，否则会慢慢腐化。SENTINEL_FOURTH。</p>
    <p>第五段：最终衡量标准是新成员的上手速度。SENTINEL_FIFTH。</p>
  </article>
  <footer>© Example Weekly</footer>
</body>
</html>`;

const EMPTY_BODY_HTML = `<!doctype html>
<html>
<head><title>空页</title></head>
<body>
  <nav>Home Archive About</nav>
</body>
</html>`;

function parse(html: string): Document {
  return new DOMParser().parseFromString(html, 'text/html');
}

afterEach(() => {
  vi.useRealTimers();
});

describe('extractArticle (Readability on a static fixture, NFR3.6)', () => {
  it('extracts the article body and title from document-like HTML', () => {
    const page = extractArticle(parse(ARTICLE_HTML));

    expect(page).not.toBeNull();
    expect(page?.body).toContain('SENTINEL_FIRST_PARAGRAPH');
    expect(page?.body).toContain('SENTINEL_FIFTH');
    expect(page?.title).toContain('设计系统的哲学');
  });

  it('resolves the favicon link against the page base URI', () => {
    expect(findFaviconUrl(parse(ARTICLE_HTML), 'https://example.com/post/1')).toBe(
      'https://example.com/favicon.ico',
    );
  });

  it('returns null for a page with no readable body (AC5.2.2 degradation arm)', () => {
    expect(extractArticle(parse(EMPTY_BODY_HTML))).toBeNull();
  });
});

describe('withExtractionGuard (3s Promise.race, NFR3.6)', () => {
  it('pins the guard duration at 3 seconds', () => {
    expect(EXTRACTION_GUARD_MS).toBe(3000);
  });

  it('yields null when extraction exceeds the guard — the submit degrades without body', async () => {
    vi.useFakeTimers();
    const never = new Promise<ExtractedPage>(() => {});
    const pending = withExtractionGuard(never);

    await vi.advanceTimersByTimeAsync(EXTRACTION_GUARD_MS - 1);
    expect(await Promise.race([pending.then(() => 'settled'), 'pending'])).toBe('pending');

    await vi.advanceTimersByTimeAsync(1);
    await expect(pending).resolves.toBeNull();
  });

  it('returns the extraction when it resolves within the guard (fast path)', async () => {
    vi.useFakeTimers();
    const page: ExtractedPage = { title: 't', body: '正文', faviconUrl: null };
    await expect(withExtractionGuard(Promise.resolve(page))).resolves.toEqual(page);
    await vi.runAllTimersAsync();
  });

  it('degrades a rejected extraction to null instead of throwing (静默降级)', async () => {
    await expect(
      withExtractionGuard(Promise.reject(new Error('Readability blew up'))),
    ).resolves.toBeNull();
  });
});
