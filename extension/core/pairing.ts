// Pairing (EC-3, fd W1): parse the pasted pairing string, validate it against
// the live server via GET /health (the contract verb, fd R-01), and persist
// the pairing state behind a small storage port.

import { internalURL, type FetchDeps, type PairingConfig } from './captureClient';

export type { PairingConfig } from './captureClient';

/**
 * Parse the pairing string. Accepted forms (fd W1.3 / frontend-components):
 * a single `host:port:token` string, or a JSON object with separate fields.
 * Tolerant of surrounding/inner whitespace; any missing segment, empty value,
 * or invalid port yields null so the options page can show an inline reason.
 */
export function parsePairingString(raw: string): PairingConfig | null {
  const text = raw.trim();
  if (!text) {
    return null;
  }
  if (text.startsWith('{')) {
    try {
      const object = JSON.parse(text) as Partial<PairingConfig>;
      return normalizePairing(object.host, object.port, object.token);
    } catch {
      return null;
    }
  }
  const segments = text.split(':').map((segment) => segment.trim());
  if (segments.length !== 3) {
    return null;
  }
  return normalizePairing(segments[0], segments[1], segments[2]);
}

function normalizePairing(host: unknown, port: unknown, token: unknown): PairingConfig | null {
  if (typeof host !== 'string' || typeof token !== 'string') {
    return null;
  }
  const portNumber = typeof port === 'number' ? port : Number(port);
  if (
    !Number.isInteger(portNumber) ||
    portNumber <= 0 ||
    portNumber > 65535 ||
    host.trim() === '' ||
    token.trim() === ''
  ) {
    return null;
  }
  return { host: host.trim(), port: portNumber, token: token.trim() };
}

export type HealthStatus = 'ok' | 'unauthorized' | 'unreachable';

/**
 * Validate a parsed pairing config against the live server: GET /health with
 * the pairing token (C4 contract verb). 200 = paired, 401 = invalid string,
 * transport failure = Curator not running (fd W1.5 pre-probe states).
 */
export async function checkHealth(
  config: PairingConfig,
  deps: FetchDeps = {},
): Promise<HealthStatus> {
  const url = internalURL(config, '/health');
  const fetchImpl = deps.fetchImpl ?? fetch;
  try {
    const response = await fetchImpl(url, {
      headers: { 'X-Curator-Token': config.token },
    });
    if (response.status === 401) {
      return 'unauthorized';
    }
    if (response.ok) {
      return 'ok';
    }
    return 'unreachable';
  } catch {
    return 'unreachable';
  }
}

/**
 * Storage port so pairing persistence is testable without chrome APIs; the
 * chrome.storage.local adapter lives in the entrypoint layer.
 */
export interface PairingStorage {
  get(): Promise<PairingConfig | null>;
  set(config: PairingConfig): Promise<void>;
  clear(): Promise<void>;
}

/** In-memory implementation: unit tests and the unpaired default state. */
export function memoryPairingStorage(initial: PairingConfig | null = null): PairingStorage {
  let current: PairingConfig | null = initial;
  return {
    async get() {
      return current;
    },
    async set(config: PairingConfig) {
      current = config;
    },
    async clear() {
      current = null;
    },
  };
}

/** Single storage key — the pairing state is one small object, nothing else. */
export const PAIRING_STORAGE_KEY = 'curator.pairing';

function isPairingConfig(value: unknown): value is PairingConfig {
  if (!value || typeof value !== 'object') {
    return false;
  }
  const candidate = value as { host?: unknown; port?: unknown; token?: unknown };
  return (
    typeof candidate.host === 'string' &&
    typeof candidate.port === 'number' &&
    typeof candidate.token === 'string'
  );
}

/**
 * Adapter over a chrome.storage-style area (injected, so the core stays
 * testable without browser APIs). Corrupt/unrelated stored shapes read as
 * unpaired instead of crashing the popup on startup.
 */
export function chromeStoragePort(area: {
  get(keys: string[]): Promise<Record<string, unknown>>;
  set(items: Record<string, unknown>): Promise<void>;
  remove(keys: string[]): Promise<void>;
}): PairingStorage {
  return {
    async get() {
      const items = await area.get([PAIRING_STORAGE_KEY]);
      const value = items[PAIRING_STORAGE_KEY];
      return isPairingConfig(value) ? value : null;
    },
    async set(config: PairingConfig) {
      await area.set({ [PAIRING_STORAGE_KEY]: config });
    },
    async clear() {
      await area.remove([PAIRING_STORAGE_KEY]);
    },
  };
}
