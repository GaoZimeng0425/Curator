import { describe, expect, it, vi, afterEach } from 'vitest';
import {
  CAPTURE_TIMEOUT_MS,
  FETCH_EXEMPTIONS,
  MULTIPART_BOUNDARY,
  buildMultipartBody,
  dataUrlToBase64,
  faviconToDataUrl,
  submitCapture,
  type PairingConfig,
} from '../core/captureClient';

// Shared fake fetch machinery: every call is recorded so destination and
// header assertions never depend on real network (NFR7.10 code-level gate).
type RecordedCall = { url: string; init: RequestInit | undefined };

const config: PairingConfig = { host: '127.0.0.1', port: 49152, token: 'pair-token-abc' };

function makeFetch(
  handler: (
    url: string,
  ) => { status: number; body?: unknown } | Promise<{ status: number; body?: unknown }>,
) {
  const calls: RecordedCall[] = [];
  const fetchImpl = (async (input: URL | RequestInfo, init?: RequestInit) => {
    calls.push({ url: String(input), init });
    const result = await handler(String(input));
    return {
      ok: result.status >= 200 && result.status < 300,
      status: result.status,
      json: async () => result.body,
    };
  }) as unknown as typeof fetch;
  return { fetchImpl, calls };
}

function indexOfBytes(haystack: Uint8Array, needle: Uint8Array): number {
  outer: for (let i = 0; i + needle.length <= haystack.length; i++) {
    for (let j = 0; j < needle.length; j++) {
      if (haystack[i + j] !== needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

afterEach(() => {
  vi.useRealTimers();
});

describe('buildMultipartBody', () => {
  it('wraps the payload part with boundary delimiters and JSON content type', () => {
    const body = buildMultipartBody({
      source: 'url',
      value: 'https://example.com/post',
      title: '扩展标题',
      body: '正文段落',
      favicon: 'QUJD',
    });
    const text = new TextDecoder().decode(body);

    expect(text).toContain(`--${MULTIPART_BOUNDARY}\r\n`);
    expect(text).toContain('Content-Disposition: form-data; name="payload"');
    expect(text).toContain('Content-Type: application/json');
    expect(text.endsWith(`--${MULTIPART_BOUNDARY}--\r\n`)).toBe(true);

    const payloadJSON = text.split('\r\n\r\n')[1]?.split('\r\n--')[0];
    expect(JSON.parse(payloadJSON ?? '')).toEqual({
      source: 'url',
      value: 'https://example.com/post',
      title: '扩展标题',
      body: '正文段落',
      favicon: 'QUJD',
    });
  });

  it('appends the image part with filename and raw bytes when provided', () => {
    const imageBytes = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x00, 0xff]);
    const body = buildMultipartBody(
      { source: 'imageData', value: 'shot.png' },
      { bytes: imageBytes, filename: 'shot.png' },
    );
    const text = new TextDecoder().decode(body);

    expect(text).toContain('Content-Disposition: form-data; name="image"; filename="shot.png"');
    expect(text).toContain('Content-Type: application/octet-stream');
    // Raw bytes survive in the body verbatim (no accidental re-encoding).
    expect(indexOfBytes(body, imageBytes)).toBeGreaterThan(0);
  });

  it('omits the image part entirely when no image is supplied', () => {
    const text = new TextDecoder().decode(
      buildMultipartBody({ source: 'url', value: 'https://example.com/x' }),
    );
    expect(text).not.toContain('name="image"');
  });
});

describe('submitCapture wire behavior', () => {
  it('POSTs multipart to http://127.0.0.1:{port}/capture with the pairing token header', async () => {
    const { fetchImpl, calls } = makeFetch(() => ({
      status: 200,
      body: { outcome: 'created', item: { canonicalKey: 'k' } },
    }));

    const result = await submitCapture(
      config,
      { source: 'url', value: 'https://example.com/a' },
      null,
      { fetchImpl },
    );

    expect(result).toEqual({ ok: true, outcome: 'created' });
    expect(calls).toHaveLength(1);
    const call = calls[0]!;
    expect(call.url).toBe('http://127.0.0.1:49152/capture');
    expect(call.init?.method).toBe('POST');
    expect(call.init?.headers).toMatchObject({
      'X-Curator-Token': 'pair-token-abc',
      'Content-Type': `multipart/form-data; boundary=${MULTIPART_BOUNDARY}`,
    });
  });

  it('maps the existing outcome and keeps only the outcome for the popup (W4)', async () => {
    const { fetchImpl } = makeFetch(() => ({
      status: 200,
      body: { outcome: 'existing', item: { canonicalKey: 'k', type: 'article' } },
    }));
    const result = await submitCapture(
      config,
      { source: 'url', value: 'https://example.com/dup' },
      null,
      { fetchImpl },
    );
    expect(result).toEqual({ ok: true, outcome: 'existing' });
  });

  it('maps 401 to unauthorized, 5xx to serverError, and network errors to unreachable', async () => {
    const unauthorized = await submitCapture(config, { source: 'url', value: 'u' }, null, {
      fetchImpl: makeFetch(() => ({ status: 401, body: { error: 'unauthorized' } })).fetchImpl,
    });
    expect(unauthorized).toEqual({ ok: false, reason: 'unauthorized' });

    const serverError = await submitCapture(config, { source: 'url', value: 's' }, null, {
      fetchImpl: makeFetch(() => ({ status: 500, body: { error: 'server-error' } })).fetchImpl,
    });
    expect(serverError).toEqual({ ok: false, reason: 'serverError' });

    const unreachable = await submitCapture(config, { source: 'url', value: 'n' }, null, {
      fetchImpl: (async () => {
        throw new TypeError('fetch failed');
      }) as unknown as typeof fetch,
    });
    expect(unreachable).toEqual({ ok: false, reason: 'unreachable' });
  });

  it('aborts at the 2s window (C4 M5): timeout wins before the server 5s budget', async () => {
    vi.useFakeTimers();
    const hangingFetch = ((_input: unknown, init?: RequestInit) =>
      new Promise((_resolve, reject) => {
        init?.signal?.addEventListener('abort', () =>
          reject(new DOMException('Aborted', 'AbortError')),
        );
      })) as unknown as typeof fetch;

    const pending = submitCapture(
      config,
      { source: 'url', value: 'https://example.com/slow' },
      null,
      { fetchImpl: hangingFetch },
    );
    await vi.advanceTimersByTimeAsync(CAPTURE_TIMEOUT_MS - 1);
    // Strictly before the window the promise is still pending — popup stays submitting.
    const raced = await Promise.race([pending.then(() => 'settled'), 'pending']);
    expect(raced).toBe('pending');

    await vi.advanceTimersByTimeAsync(1);
    await expect(pending).resolves.toEqual({ ok: false, reason: 'timeout' });
  });
});

describe('destination allowlist (NFR7.10)', () => {
  it('refuses to submit anywhere but 127.0.0.1 — fetch is never called', async () => {
    const { fetchImpl, calls } = makeFetch(() => ({ status: 200, body: { outcome: 'created' } }));
    const evil: PairingConfig = { host: 'example.com', port: 49152, token: 't' };

    await expect(
      submitCapture(evil, { source: 'url', value: 'https://example.com/x' }, null, { fetchImpl }),
    ).rejects.toThrow(/127\.0\.0\.1/);
    expect(calls).toHaveLength(0);
  });

  it('pins the exemption list: favicon-to-data-url is the only non-loopback fetch', () => {
    // 增删改豁免项必须改这条断言（安全设计：豁免清单是显式契约，不是默认放行）。
    expect(FETCH_EXEMPTIONS).toEqual(['favicon-to-data-url']);
  });
});

describe('favicon conversion (the single exemption)', () => {
  it('fetches the icon and returns a data: URL isolating the original origin', async () => {
    const bytes = new Uint8Array([0x89, 0x50, 0x4e, 0x47]);
    const fetchImpl = (async () => ({
      ok: true,
      blob: async () => new Blob([bytes], { type: 'image/png' }),
    })) as unknown as typeof fetch;

    const dataUrl = await faviconToDataUrl('https://example.com/favicon.ico', { fetchImpl });

    expect(dataUrl).toMatch(/^data:image\/png;base64,/);
    expect(dataUrlToBase64(dataUrl ?? '')).toBe(btoa(String.fromCharCode(...bytes)));
  });

  it('returns null on failure — the TypeBadge fallback covers the missing icon', async () => {
    const failing = (async () => {
      throw new TypeError('blocked by CORS reality');
    }) as unknown as typeof fetch;
    expect(
      await faviconToDataUrl('https://example.com/favicon.ico', { fetchImpl: failing }),
    ).toBeNull();

    const notFound = (async () => ({
      ok: false,
      status: 404,
      blob: async () => new Blob(),
    })) as unknown as typeof fetch;
    expect(
      await faviconToDataUrl('https://example.com/favicon.ico', { fetchImpl: notFound }),
    ).toBeNull();
  });
});
