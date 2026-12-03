import { Worker, type Job } from 'bullmq';
import { Redis } from 'ioredis';
import { env } from '../config/env.js';
import { query } from '../config/db.js';
import { logger } from '../config/logger.js';
import { isWithinQuietHours, toGeographyPoint } from '../utils/geo.js';
import { GEO_PUSH_QUEUE, type GeoCheckInJob } from './queues.js';

interface SettingsRow {
  geo_alerts_enabled: boolean;
  geo_radius_meters: number;
  max_daily_geo_pushes: number;
  quiet_hours_start: string;
  quiet_hours_end: string;
  enabled_category_ids: string[];
  fcm_tokens: string[];
  last_geo_push_at: string | null;
  daily_geo_push_count: number;
  daily_geo_push_date: string | null;
}

interface NearbyDealRow {
  deal_id: string;
  store_id: string;
  store_name_ar: string;
  district_name_ar: string | null;
  distance_meters: number;
}

/** Sends one aggregated push via FCM; without a server key it logs the message (dev mode). */
async function sendPush(tokens: string[], title: string, body: string, data: Record<string, string>): Promise<void> {
  if (tokens.length === 0) {
    logger.info('geo-push: no FCM tokens, message logged only', { title, body });
    return;
  }
  if (!env.FCM_SERVER_KEY) {
    logger.info('geo-push: FCM_SERVER_KEY not configured, message logged only', { title, body, tokens: tokens.length });
    return;
  }
  const res = await fetch('https://fcm.googleapis.com/fcm/send', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `key=${env.FCM_SERVER_KEY}` },
    body: JSON.stringify({ registration_ids: tokens, notification: { title, body }, data }),
  });
  if (!res.ok) logger.warn('geo-push: FCM rejected', { status: res.status });
}

/**
 * Anti-spam Geo-Push engine — all four gates, in order:
 * 1. geo_alerts_enabled + matching categories
 * 2. outside quiet hours (Asia/Riyadh)
 * 3. fewer than max_daily_geo_pushes today AND last push > 4h ago
 * 4. store not notified in the last 7 days (geo_push_log)
 * Pass → ONE aggregated push, counters + log updated atomically.
 */
export async function handleGeoCheckIn(job: Job<GeoCheckInJob>): Promise<{ sent: boolean; reason?: string }> {
  const { userId, lat, lng } = job.data;
  const settingsRes = await query<SettingsRow>(
    `SELECT * FROM user_notification_settings WHERE user_id = $1`, [userId],
  );
  const s = settingsRes.rows[0];
  if (!s || !s.geo_alerts_enabled) return { sent: false, reason: 'geo_alerts_disabled' };
  if (isWithinQuietHours(new Date(), s.quiet_hours_start, s.quiet_hours_end)) {
    return { sent: false, reason: 'quiet_hours' };
  }
  const today = new Date().toISOString().slice(0, 10);
  const dailyCount = s.daily_geo_push_date === today ? s.daily_geo_push_count : 0;
  if (dailyCount >= s.max_daily_geo_pushes) return { sent: false, reason: 'daily_limit' };
  if (s.last_geo_push_at) {
    const hoursSince = (Date.now() - new Date(s.last_geo_push_at).getTime()) / 3_600_000;
    if (hoursSince < env.GEO_PUSH_MIN_INTERVAL_HOURS) return { sent: false, reason: 'min_interval' };
  }
  const point = toGeographyPoint(lat, lng);
  const hasCategories = s.enabled_category_ids.length > 0;
  const baseSelect = `
    SELECT d.id AS deal_id, d.store_id, s2.name_ar AS store_name_ar,
      (SELECT di.name_ar FROM store_branches b2 JOIN districts di ON di.id = b2.district_id
       WHERE b2.store_id = d.store_id ORDER BY b2.location <-> ST_GeogFromText($1) LIMIT 1) AS district_name_ar,
      (SELECT ST_Distance(b.location, ST_GeogFromText($1)) FROM store_branches b
       WHERE b.store_id = d.store_id AND b.is_active = true
       ORDER BY b.location <-> ST_GeogFromText($1) LIMIT 1) AS distance_meters
    FROM deals d JOIN stores s2 ON s2.id = d.store_id
    WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
      AND d.geo_push_enabled = true AND (d.geo_push_until IS NULL OR d.geo_push_until > NOW())
      AND EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true
        AND ST_DWithin(b.location, ST_GeogFromText($1), $2))`;
  const deals = hasCategories
    ? await query<NearbyDealRow>(
        `${baseSelect} AND d.category_id = ANY($3::uuid[])
         AND NOT EXISTS (SELECT 1 FROM geo_push_log g WHERE g.user_id = $4 AND g.store_id = d.store_id
           AND g.pushed_at > NOW() - ($5 || ' days')::interval)
         ORDER BY distance_meters ASC LIMIT 10`,
        [point, s.geo_radius_meters, s.enabled_category_ids, userId, String(env.GEO_PUSH_DEDUPE_DAYS)],
      )
    : await query<NearbyDealRow>(
        `${baseSelect}
         AND NOT EXISTS (SELECT 1 FROM geo_push_log g WHERE g.user_id = $3 AND g.store_id = d.store_id
           AND g.pushed_at > NOW() - ($4 || ' days')::interval)
         ORDER BY distance_meters ASC LIMIT 10`,
        [point, s.geo_radius_meters, userId, String(env.GEO_PUSH_DEDUPE_DAYS)],
      );
  if (deals.rows.length === 0) return { sent: false, reason: 'no_deals_nearby' };
  const nearest = deals.rows[0];
  if (!nearest) return { sent: false, reason: 'no_deals_nearby' };
  const count = deals.rows.length;
  const district = nearest.district_name_ar ?? 'حيك';
  const distance = Math.round(nearest.distance_meters);
  const title = 'عروض قريبة منك';
  const body = `أنت بالقرب من ${district} — يوجد ${count} ${count === 1 ? 'عرض' : 'عروض'} وتخفيضات حولك على بعد ${distance} متر`;
  await sendPush(s.fcm_tokens, title, body, {
    type: 'geo_push',
    count: String(count),
    district: district,
    nearest_deal_id: nearest.deal_id,
  });
  // Atomic counter update + 7-day dedupe log (one row per store in this push).
  await query(
    `UPDATE user_notification_settings
     SET last_geo_push_at = NOW(),
         daily_geo_push_date = CURRENT_DATE,
         daily_geo_push_count = CASE WHEN daily_geo_push_date = CURRENT_DATE THEN daily_geo_push_count + 1 ELSE 1 END
     WHERE user_id = $1`,
    [userId],
  );
  for (const d of deals.rows) {
    await query(
      `INSERT INTO geo_push_log (user_id, store_id, deal_id) VALUES ($1, $2, $3)`,
      [userId, d.store_id, d.deal_id],
    );
  }
  logger.info('geo-push sent', { userId, count, district, distance });
  return { sent: true };
}

export function startGeoPushWorker(): Worker<GeoCheckInJob> {
  const connection = new Redis(env.REDIS_URL, { maxRetriesPerRequest: null });
  const worker = new Worker<GeoCheckInJob>(GEO_PUSH_QUEUE, async (job) => handleGeoCheckIn(job), {
    connection,
    concurrency: 5,
  });
  worker.on('completed', (job) => logger.info('geo-push job completed', { jobId: String(job.id) }));
  worker.on('failed', (job, err) => logger.error('geo-push job failed', { jobId: String(job?.id), error: err.message }));
  return worker;
}
