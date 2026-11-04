// Capture client (EC-2): the single network exit toward Curator.
// Everything here is pinned to the loopback allowlist (NFR7.10) and the 2s
// client window (C4 M5) — the client fails first instead of racing the
// server's 5s budget.

export const LOOPBACK_HOST = '127.0.0.1';

/** Client submit window (C4 M5): shorter than the server's 5s hard budget. */
export const CAPTURE_TIMEOUT_MS = 2000;

/**
 * The explicit list of fetch purposes allowed to leave the loopback
 * (security design NFR7.10). Exactly one entry: converting the tab favicon
 * to a data: URL so the popup never embeds the original origin. Adding,
 * removing, or renaming an exemption must update the pinning test.
 */
export const FETCH_EXEMPTIONS = ['favicon-to-data-url'] as const;

/** Pairing state shared by captureClient and pairing (fd W1). */
export interface PairingConfig {
  host: string;
  port: number;
  token: string;
}

/** C2 payload as sent by the extension (additive keys: body/title/favicon). */
export interface CapturePayloadInput {
  source: 'url' | 'imageData' | 'name';
  value: string;
  tags?: string[];
  note?: string;
  body?: string;
  title?: string;
  /** Wire form is a base64 string (W3.2) — the server decodes and stores it. */
  favicon?: string;
}

export interface ImagePart {
  bytes: Uint8Array<ArrayBuffer>;
  filename: string;
}

/**
 * Destination guard for every privileged fetch: the extension only ever talks
 * to Curator itself. Throws before any network call so a mistyped pairing
 * config can never turn the extension into an outbound client.
 */
export function assertInternalDestination(url: URL): void {
  if (url.hostname !== LOOPBACK_HOST) {
    throw new Error(`destination must be loopback ${LOOPBACK_HOST}, got ${url.hostname}`);
  }
}

export function internalURL(config: PairingConfig, path: string): URL {
  const url = new URL(`http://${config.host}:${config.port}${path}`);
  assertInternalDestination(url);
  return url;
}

export const MULTIPART_BOUNDARY = 'curator-extension-boundary';

/**
 * Single-pass multipart construction (W4): payload JSON part + optional image
 * part. Unknown parts are ignored by the server (u3), so the shape stays
 * forward-compatible.
 */
export function buildMultipartBody(
  payload: CapturePayloadInput,
  image?: ImagePart | null,
  boundary: string = MULTIPART_BOUNDARY,
): Uint8Array<ArrayBuffer> {
  const encoder = new TextEncoder();
  const chunks: Uint8Array[] = [];

  const text = (value: string) => chunks.push(encoder.encode(value));
  text(`--${boundary}\r\n`);
  text('Content-Disposition: form-data; name="payload"\r\n');
  text('Content-Type: application/json\r\n\r\n');
  text(JSON.stringify(payload));
  text('\r\n');

  if (image) {
    text(`--${boundary}\r\n`);
    text(`Content-Disposition: form-data; name="image"; filename="${image.filename}"\r\n`);
    text('Content-Type: application/octet-stream\r\n\r\n');
    chunks.push(image.bytes);
    text('\r\n');
  }

  text(`--${boundary}--\r\n`);

  const total = chunks.reduce((sum, chunk) => sum + chunk.length, 0);
  const body = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.length;
  }
  return body;
}

export type CaptureOutcome = 'created' | 'existing';
export type CaptureFailureReason = 'timeout' | 'unauthorized' | 'serverError' | 'unreachable';

export type SubmitResult =
  { ok: true; outcome: CaptureOutcome } | { ok: false; reason: CaptureFailureReason };

export interface FetchDeps {
  /** Injected seam so tests can pin destination/headers without real network. */
  fetchImpl?: typeof fetch;
}

/**
 * POST /capture with the pairing token. The 200 wire carries {outcome, item}
 * but only `outcome` is consumed (W4) — the popup shows created/existing as ✓.
 */
export async function submitCapture(
  config: PairingConfig,
  payload: CapturePayloadInput,
  image?: ImagePart | null,
  deps: FetchDeps = {},
): Promise<SubmitResult> {
  const url = internalURL(config, '/capture');
  const fetchImpl = deps.fetchImpl ?? fetch;
  const body = buildMultipartBody(payload, image);
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), CAPTURE_TIMEOUT_MS);

  try {
    const response = await fetchImpl(url, {
      method: 'POST',
      headers: {
        'Content-Type': `multipart/form-data; boundary=${MULTIPART_BOUNDARY}`,
        'X-Curator-Token': config.token,
      },
      body,
      signal: controller.signal,
    });
    if (response.status === 401) {
      return { ok: false, reason: 'unauthorized' };
    }
    if (response.status === 200) {
      const wire = (await response.json()) as { outcome?: string };
      if (wire.outcome === 'created' || wire.outcome === 'existing') {
        return { ok: true, outcome: wire.outcome };
      }
      return { ok: false, reason: 'serverError' };
    }
    return { ok: false, reason: 'serverError' };
  } catch {
    // Distinguish the client window from transport failure: only a request
    // aborted by our own timer counts as timeout (NFR2.4).
    if (controller.signal.aborted) {
      return { ok: false, reason: 'timeout' };
    }
    return { ok: false, reason: 'unreachable' };
  } finally {
    clearTimeout(timer);
  }
}

/** Strips the data: prefix so the payload favicon field is bare base64 (W3.2). */
export function dataUrlToBase64(dataUrl: string): string {
  const marker = 'base64,';
  const index = dataUrl.indexOf(marker);
  return index >= 0 ? dataUrl.slice(index + marker.length) : dataUrl;
}

/**
 * The single exempted fetch (FETCH_EXEMPTIONS): pulls the tab favicon and
 * re-encodes it as a data: URL so the popup image never references the
 * original origin. Any failure yields null — the TypeBadge color bar is the
 * designed fallback, not an error.
 */
export async function faviconToDataUrl(
  favIconUrl: string,
  deps: FetchDeps = {},
): Promise<string | null> {
  const fetchImpl = deps.fetchImpl ?? fetch;
  try {
    const response = await fetchImpl(favIconUrl);
    if (!response.ok) {
      return null;
    }
    const blob = await response.blob();
    const bytes = new Uint8Array(await blob.arrayBuffer());
    let binary = '';
    const chunkSize = 0x8000;
    for (let i = 0; i < bytes.length; i += chunkSize) {
      binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
    }
    return `data:${blob.type || 'image/png'};base64,${btoa(binary)}`;
  } catch {
    return null;
  }
}
