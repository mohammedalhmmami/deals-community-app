import { Redis } from 'ioredis';
import { env } from './env.js';
import { logger } from './logger.js';

/**
 * Optional Redis: the API works without it (OTP + idempotency fall back
 * to in-memory stores), but BullMQ workers require it.
 */
let redis: Redis | null = null;

export function getRedis(): Redis | null {
  if (redis) return redis;
  try {
    redis = new Redis(env.REDIS_URL, {
      maxRetriesPerRequest: 2,
      lazyConnect: true,
      enableReadyCheck: false,
    });
    redis.on('error', (err) => logger.warn('redis error', { error: err.message }));
  } catch (err) {
    logger.warn('redis unavailable, using in-memory fallbacks', {
      error: err instanceof Error ? err.message : String(err),
    });
    redis = null;
  }
  return redis;
}

export async function checkRedis(): Promise<boolean> {
  const client = getRedis();
  if (!client) return false;
  try {
    await client.ping();
    return true;
  } catch {
    return false;
  }
}
