import type { FastifyRequest, FastifyReply } from 'fastify';
import { ApiError } from '../utils/errors.js';
import { logger } from '../config/logger.js';

interface Bucket {
  tokens: number;
  lastRefill: number;
}

/**
 * In-memory token-bucket rate limiter (per IP + route key).
 * Redis-backed limiting is the production upgrade path; this implementation
 * is correct for a single instance and never fails open on Redis loss.
 */
const buckets = new Map<string, Bucket>();

export interface RateLimitOptions {
  /** max requests per window */
  max: number;
  /** window in milliseconds */
  windowMs: number;
  keyPrefix: string;
}

export function rateLimit(opts: RateLimitOptions) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    const ip = req.ip ?? 'unknown';
    const key = `${opts.keyPrefix}:${ip}:${req.routeOptions?.url ?? req.url}`;
    const now = Date.now();
    let bucket = buckets.get(key);
    if (!bucket) {
      bucket = { tokens: opts.max, lastRefill: now };
      buckets.set(key, bucket);
    }
    const elapsed = now - bucket.lastRefill;
    const refill = Math.floor((elapsed / opts.windowMs) * opts.max);
    if (refill > 0) {
      bucket.tokens = Math.min(opts.max, bucket.tokens + refill);
      bucket.lastRefill = now;
    }
    if (bucket.tokens <= 0) {
      reply.header('Retry-After', String(Math.ceil(opts.windowMs / 1000)));
      logger.warn('rate limited', { key, ip });
      throw new ApiError('RATE_LIMITED', 'طلبات كثيرة جداً، حاول بعد قليل');
    }
    bucket.tokens -= 1;
    reply.header('X-RateLimit-Remaining', String(bucket.tokens));
    reply.header('X-RateLimit-Limit', String(opts.max));
  };
}

/** Pre-tuned limiters per route family. */
export const authRateLimit = rateLimit({ max: 10, windowMs: 60_000, keyPrefix: 'auth' });
export const otpRateLimit = rateLimit({ max: 5, windowMs: 60_000, keyPrefix: 'otp' });
export const writeRateLimit = rateLimit({ max: 60, windowMs: 60_000, keyPrefix: 'write' });
export const generalRateLimit = rateLimit({ max: 300, windowMs: 60_000, keyPrefix: 'general' });
