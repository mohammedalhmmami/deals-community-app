import { Worker } from 'bullmq';
import { Redis } from 'ioredis';
import { env } from '../config/env.js';
import { query } from '../config/db.js';
import { logger } from '../config/logger.js';
import { EXPIRY_QUEUE } from './queues.js';

/**
 * Auto-expiry: runs every minute (repeatable job scheduled in queues.ts).
 * - deals past expires_at → expired (removed from active feeds/maps by status filter)
 * - featured flags whose featured_until passed → cleared
 * - geo-push boosts whose geo_push_until passed → disabled
 * - merchant promotions past ends_at → expired
 * All four updates are idempotent, so a re-run is harmless.
 */
export async function runExpiryPass(): Promise<{
  expired_deals: number;
  unfeatured: number;
  geo_disabled: number;
  expired_promotions: number;
}> {
  const expired = await query<{ n: string }>(
    `UPDATE deals SET status = 'expired' WHERE status = 'active' AND expires_at <= NOW() RETURNING id`,
  );
  const unfeatured = await query(
    `UPDATE deals SET is_featured = false WHERE is_featured = true AND featured_until IS NOT NULL AND featured_until <= NOW()`,
  );
  const geoDisabled = await query(
    `UPDATE deals SET geo_push_enabled = false WHERE geo_push_enabled = true AND geo_push_until IS NOT NULL AND geo_push_until <= NOW()`,
  );
  const promos = await query(
    `UPDATE merchant_promotions SET status = 'expired' WHERE status = 'active' AND ends_at <= NOW()`,
  );
  const result = {
    expired_deals: expired.rowCount ?? 0,
    unfeatured: unfeatured.rowCount ?? 0,
    geo_disabled: geoDisabled.rowCount ?? 0,
    expired_promotions: promos.rowCount ?? 0,
  };
  if (result.expired_deals > 0 || result.expired_promotions > 0) {
    logger.info('expiry pass', result);
  }
  return result;
}

export function startExpiryWorker(): Worker {
  const connection = new Redis(env.REDIS_URL, { maxRetriesPerRequest: null });
  const worker = new Worker(EXPIRY_QUEUE, async () => runExpiryPass(), { connection, concurrency: 1 });
  worker.on('failed', (_job, err) => logger.error('expiry job failed', { error: err.message }));
  return worker;
}
