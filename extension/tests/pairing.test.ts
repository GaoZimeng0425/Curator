import { describe, expect, it } from 'vitest';
import {
  checkHealth,
  chromeStoragePort,
  memoryPairingStorage,
  parsePairingString,
  type PairingConfig,
} from '../core/pairing';

function makeFetch(status: number) {
  const calls: { url: string; init: RequestInit | undefined }[] = [];
  const fetchImpl = (async (input: URL | RequestInfo, init?: RequestInit) => {
    calls.push({ url: String(input), init });
    return { ok: status === 200, status, json: async () => ({}) };
  }) as unknown as typeof fetch;
  return { fetchImpl, calls };
}

describe('parsePairingString (fd W1, tolerant parsing)', () => {
  it('parses a canonical host:port:token string', () => {
    expect(parsePairingString('127.0.0.1:49152:abcdef0123456789')).toEqual({
      host: '127.0.0.1',
      port: 49152,
      token: 'abcdef0123456789',
    });
  });

  it('tolerates surrounding whitespace and stray spaces around segments', () => {
    expect(parsePairingString('  127.0.0.1 : 49152 : abcdef  \n')).toEqual({
      host: '127.0.0.1',
      port: 49152,
      token: 'abcdef',
    });
  });

  it('rejects missing segments', () => {
    expect(parsePairingString('127.0.0.1:49152')).toBeNull();
    expect(parsePairingString('127.0.0.1')).toBeNull();
    expect(parsePairingString('')).toBeNull();
    expect(parsePairingString('   ')).toBeNull();
  });

  it('rejects empty host or token', () => {
    expect(parsePairingString(':49152:token')).toBeNull();
    expect(parsePairingString('127.0.0.1:49152:')).toBeNull();
    expect(parsePairingString('127.0.0.1:49152:   ')).toBeNull();
  });

  it('rejects non-numeric or out-of-range ports', () => {
    expect(parsePairingString('127.0.0.1:abc:token')).toBeNull();
    expect(parsePairingString('127.0.0.1:0:token')).toBeNull();
    expect(parsePairingString('127.0.0.1:70000:token')).toBeNull();
  });

  it('accepts the JSON form (separate fields) and rejects incomplete JSON', () => {
    const json = JSON.stringify({ host: '127.0.0.1', port: 49152, token: 'tok' });
    expect(parsePairingString(json)).toEqual({ host: '127.0.0.1', port: 49152, token: 'tok' });
    expect(parsePairingString('{"host":"127.0.0.1","port":49152}')).toBeNull();
    expect(parsePairingString('{"host":')).toBeNull();
  });
});

describe('checkHealth (GET /health is the pairing verb, fd R-01)', () => {
  const config: PairingConfig = { host: '127.0.0.1', port: 49152, token: 'pair-token' };

  it('sends the token header to /health and maps 200 to ok', async () => {
    const { fetchImpl, calls } = makeFetch(200);
    await expect(checkHealth(config, { fetchImpl })).resolves.toBe('ok');
    const call = calls[0]!;
    expect(call.url).toBe('http://127.0.0.1:49152/health');
    expect(call.init?.method ?? 'GET').toBe('GET');
    expect(call.init?.headers).toMatchObject({ 'X-Curator-Token': 'pair-token' });
  });

  it('maps 401 to unauthorized (invalid pairing string)', async () => {
    const { fetchImpl } = makeFetch(401);
    await expect(checkHealth(config, { fetchImpl })).resolves.toBe('unauthorized');
  });

  it('maps network failure to unreachable (Curator not running)', async () => {
    const fetchImpl = (async () => {
      throw new TypeError('connect ECONNREFUSED');
    }) as unknown as typeof fetch;
    await expect(checkHealth(config, { fetchImpl })).resolves.toBe('unreachable');
  });

  it('refuses to probe a non-loopback host — fetch is never called', async () => {
    const { fetchImpl, calls } = makeFetch(200);
    const evil: PairingConfig = { host: 'example.com', port: 80, token: 't' };
    await expect(checkHealth(evil, { fetchImpl })).rejects.toThrow(/127\.0\.0\.1/);
    expect(calls).toHaveLength(0);
  });
});

describe('pairing storage port', () => {
  it('round-trips set/get and clear', async () => {
    const storage = memoryPairingStorage();
    expect(await storage.get()).toBeNull();

    const config: PairingConfig = { host: '127.0.0.1', port: 49152, token: 'tok' };
    await storage.set(config);
    expect(await storage.get()).toEqual(config);

    await storage.clear();
    expect(await storage.get()).toBeNull();
  });

  it('adapters over a chrome.storage-shaped area, reading corrupt data as unpaired', async () => {
    const backing = new Map<string, unknown>([
      ['curator.pairing', { host: '127.0.0.1', port: 49152, token: 'tok' }],
      ['unrelated', 1],
    ]);
    const storage = chromeStoragePort({
      get: async (keys) => Object.fromEntries(keys.map((key) => [key, backing.get(key)])),
      set: async (items) => {
        for (const [key, value] of Object.entries(items)) {
          backing.set(key, value);
        }
      },
      remove: async (keys) => {
        for (const key of keys) {
          backing.delete(key);
        }
      },
    });

    expect(await storage.get()).toEqual({ host: '127.0.0.1', port: 49152, token: 'tok' });
    await storage.clear();
    expect(await storage.get()).toBeNull();

    backing.set('curator.pairing', { host: 42, port: 'x' });
    expect(await storage.get()).toBeNull();
  });
});
