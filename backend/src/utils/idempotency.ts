import { createHash } from 'node:crypto';
import { getRedis } from '../config/redis.js';

interface Entry {
  fingerprint: string;
  expiresAt: number;
}

/** In-memory fallback; Redis is used when available. */
const memory = new Map<string, Entry>();
const TTL_MS = 10 * 60 * 1000; // 10 minutes

function fingerprint(key: string, scope: string): string {
  return createHash('sha256').update(`${scope}:${key}`).digest('hex');
}

/**
 * Idempotency guard for non-safe writes (track / vote / promote).
 * Returns true when this is the FIRST time this key+scope is seen,
 * false when it is a replay — replays must return the original result
 * (or a 200 with no side effect) instead of double-counting.
 */
export async function checkIdempotency(key: string | undefined, scope: string): Promise<boolean> {
  if (!key) return true; // no key supplied: caller falls back to DB-level dedupe
  const fp = fingerprint(key, scope);
  const redis = getRedis();
  if (redis) {
    const set = await redis.set(`idem:${fp}`, '1', 'PX', TTL_MS, 'NX');
    return set === 'OK';
  }
  const existing = memory.get(fp);
  if (existing && existing.expiresAt > Date.now()) return false;
  memory.set(fp, { fingerprint: fp, expiresAt: Date.now() + TTL_MS });
  return true;
}
