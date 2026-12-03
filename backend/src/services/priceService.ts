import type { PoolClient } from 'pg';
import { query, withTx } from '../config/db.js';
import { ApiError, notFound } from '../utils/errors.js';
import { logger } from '../config/logger.js';
import { env } from '../config/env.js';
import { awardPoints } from './pointsService.js';

export interface PriceHistoryRow {
  id: string;
  deal_id: string;
  discounted_price: string | null;
  original_price: string | null;
  discount_percentage: number | null;
  source: string;
  recorded_at: string;
}

/** يسجّل سعراً جديداً في السجل. يُستدعى عند إنشاء العرض وعند كل تغيير سعر. */
export async function recordPrice(
  client: PoolClient,
  dealId: string,
  prices: { discounted_price: number | null; original_price: number | null; discount_percentage: number },
  source: 'deal_create' | 'deal_update' | 'snapshot',
): Promise<void> {
  await client.query(
    `INSERT INTO price_history (deal_id, discounted_price, original_price, discount_percentage, source)
     VALUES ($1, $2, $3, $4, $5)`,
    [dealId, prices.discounted_price, prices.original_price, prices.discount_percentage, source],
  );
}

/** نسخة مستقلة (خارج معاملة) لتسجيل سعر بعد تحديث منفرد للعرض. */
export async function recordPriceNow(
  dealId: string,
  prices: { discounted_price: number | null; original_price: number | null; discount_percentage: number },
  source: 'deal_create' | 'deal_update' | 'snapshot',
): Promise<void> {
  await query(
    `INSERT INTO price_history (deal_id, discounted_price, original_price, discount_percentage, source)
     VALUES ($1, $2, $3, $4, $5)`,
    [dealId, prices.discounted_price, prices.original_price, prices.discount_percentage, source],
  );
}

export async function getPriceHistory(dealId: string, page: number, limit: number): Promise<{ items: PriceHistoryRow[]; total: number; lowest_price: string | null; highest_price: string | null }> {
  const exists = await query(`SELECT 1 FROM deals WHERE id = $1`, [dealId]);
  if (exists.rowCount === 0) throw notFound('العرض');
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM price_history WHERE deal_id = $1`, [dealId],
  );
  const rows = await query<PriceHistoryRow>(
    `SELECT id, deal_id, discounted_price, original_price, discount_percentage, source, recorded_at
     FROM price_history WHERE deal_id = $1 ORDER BY recorded_at DESC LIMIT $2 OFFSET $3`,
    [dealId, limit, (page - 1) * limit],
  );
  const extremes = await query<{ lowest_price: string | null; highest_price: string | null }>(
    `SELECT MIN(discounted_price)::text AS lowest_price, MAX(discounted_price)::text AS highest_price
     FROM price_history WHERE deal_id = $1 AND discounted_price IS NOT NULL`,
    [dealId],
  );
  return {
    items: rows.rows,
    total: Number(total.rows[0]?.total ?? 0),
    lowest_price: extremes.rows[0]?.lowest_price ?? null,
    highest_price: extremes.rows[0]?.highest_price ?? null,
  };
}

export interface PriceDropAlertRow {
  id: string;
  deal_id: string;
  target_price: string | null;
  min_drop_percent: number | null;
  is_active: boolean;
  last_notified_at: string | null;
  created_at: string;
}

export async function createPriceDropAlert(
  userId: string,
  input: { deal_id: string; target_price?: number; min_drop_percent?: number },
): Promise<PriceDropAlertRow> {
  const deal = await query<{ discounted_price: string | null; status: string }>(
    `SELECT discounted_price, status FROM deals WHERE id = $1`, [input.deal_id],
  );
  if (!deal.rows[0]) throw notFound('العرض');
  if (deal.rows[0].status !== 'active') throw new ApiError('INVALID_STATE', 'تنبيه انخفاض السعر متاح للعروض النشطة فقط');
  const res = await query<PriceDropAlertRow>(
    `INSERT INTO price_drop_alerts (user_id, deal_id, target_price, min_drop_percent)
     VALUES ($1, $2, $3, $4)
     ON CONFLICT (user_id, deal_id) DO UPDATE
       SET target_price = EXCLUDED.target_price, min_drop_percent = EXCLUDED.min_drop_percent,
           is_active = TRUE, updated_at = NOW()
     RETURNING id, deal_id, target_price, min_drop_percent, is_active, last_notified_at, created_at`,
    [userId, input.deal_id, input.target_price ?? null, input.min_drop_percent ?? null],
  );
  const row = res.rows[0];
  if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء التنبيه');
  return row;
}

export async function listPriceDropAlerts(userId: string): Promise<PriceDropAlertRow[]> {
  const res = await query<PriceDropAlertRow>(
    `SELECT p.id, p.deal_id, p.target_price, p.min_drop_percent, p.is_active, p.last_notified_at, p.created_at
     FROM price_drop_alerts p WHERE p.user_id = $1 ORDER BY p.created_at DESC`,
    [userId],
  );
  return res.rows;
}

export async function deletePriceDropAlert(userId: string, alertId: string): Promise<void> {
  const res = await query(`DELETE FROM price_drop_alerts WHERE id = $1 AND user_id = $2`, [alertId, userId]);
  if (res.rowCount === 0) throw notFound('التنبيه');
}

/**
 * لقطة الأسعار الدورية (كل 6 ساعات عبر BullMQ) + فحص تنبيهات انخفاض السعر.
 * - لكل عرض نشط بسعر: إن اختلف سعره الحالي عن آخر سعر مسجّل، يُسجَّل صف جديد
 *   في price_history (source='snapshot') وتُلتقط لقطة إحصاءات اليوم.
 * - عند انخفاض السعر: كل تنبيه مفعّل يتحقق شرطه (سعر <= الهدف، أو نسبة
 *   الانخفاض >= الحد) ولم يُبلَّغ عنه خلال 24 ساعة، يُرسَل له push عبر FCM
 *   (بلا مفتاح: يُسجَّل في السجلات فقط — نفس نمط geoPushWorker)، ويُمنح
 *   المستخدم +2 نقطة مرة واحدة لكل عرض (dedupe في points_ledger).
 */
export async function runPriceSnapshotPass(): Promise<{
  deals_checked: number;
  prices_recorded: number;
  drops_found: number;
  alerts_sent: number;
}> {
  const deals = await query<{
    id: string; discounted_price: string | null; original_price: string | null;
    discount_percentage: number; views_count: number; code_copies_count: number;
    map_clicks_count: number; external_clicks_count: number; title_ar: string;
  }>(
    `SELECT id, discounted_price, original_price, discount_percentage, views_count,
            code_copies_count, map_clicks_count, external_clicks_count, title_ar
     FROM deals WHERE status = 'active' AND discounted_price IS NOT NULL`,
  );
  let pricesRecorded = 0;
  let dropsFound = 0;
  let alertsSent = 0;

  for (const deal of deals.rows) {
    const latest = await query<{ discounted_price: string | null }>(
      `SELECT discounted_price FROM price_history WHERE deal_id = $1 ORDER BY recorded_at DESC LIMIT 1`,
      [deal.id],
    );
    const prevPrice = latest.rows[0]?.discounted_price;
    const currentPrice = deal.discounted_price;
    const changed = prevPrice === undefined || prevPrice === null || Number(prevPrice) !== Number(currentPrice);
    if (changed) {
      await withTx(async (client) => {
        await recordPrice(client, deal.id, {
          discounted_price: Number(currentPrice),
          original_price: deal.original_price ? Number(deal.original_price) : null,
          discount_percentage: deal.discount_percentage,
        }, 'snapshot');
        await client.query(
          `INSERT INTO deal_daily_stats (deal_id, stat_date, views_count, code_copies_count, map_clicks_count, external_clicks_count)
           VALUES ($1, CURRENT_DATE, $2, $3, $4, $5)
           ON CONFLICT (deal_id, stat_date) DO UPDATE
             SET views_count = EXCLUDED.views_count, code_copies_count = EXCLUDED.code_copies_count,
                 map_clicks_count = EXCLUDED.map_clicks_count, external_clicks_count = EXCLUDED.external_clicks_count`,
          [deal.id, deal.views_count, deal.code_copies_count, deal.map_clicks_count, deal.external_clicks_count],
        );
      });
      pricesRecorded += 1;
    }
    if (prevPrice === undefined || prevPrice === null) continue;
    const prev = Number(prevPrice);
    const curr = Number(currentPrice);
    if (curr >= prev) continue; // ليس انخفاضاً
    dropsFound += 1;
    const dropPercent = Math.round(((prev - curr) / prev) * 100);
    // جلب كل التنبيهات المفعّلة التي لم تُبلَّغ خلال 24 ساعة؛ الفلترة الدقيقة
    // على شرطي السعر/النسبة تتم في الكود أدناه (SQL NULL يجعل المقارنات غامضة).
    const alerts = await query<{
      id: string; user_id: string; target_price: string | null; min_drop_percent: number | null;
      last_notified_at: string | null; fcm_tokens: unknown;
    }>(
      `SELECT a.id, a.user_id, a.target_price, a.min_drop_percent, a.last_notified_at,
              COALESCE(s.fcm_tokens, '[]'::jsonb) AS fcm_tokens
       FROM price_drop_alerts a
       LEFT JOIN user_notification_settings s ON s.user_id = a.user_id
       WHERE a.deal_id = $1 AND a.is_active = TRUE
         AND (a.last_notified_at IS NULL OR a.last_notified_at < NOW() - INTERVAL '24 hours')`,
      [deal.id],
    );
    for (const alert of alerts.rows) {
      const targetHit = alert.target_price !== null && curr <= Number(alert.target_price);
      const percentHit = alert.min_drop_percent !== null && dropPercent >= alert.min_drop_percent;
      if (!targetHit && !percentHit) continue;
      const tokens = Array.isArray(alert.fcm_tokens) ? (alert.fcm_tokens as string[]) : [];
      const title = 'انخفض سعر عرض تتابعه';
      const body = `«${deal.title_ar}» انخفض من ${prev} إلى ${curr} ر.س (خصم إضافي ${dropPercent}%)`;
      if (tokens.length > 0 && env.FCM_SERVER_KEY) {
        const res = await fetch('https://fcm.googleapis.com/fcm/send', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Authorization: `key=${env.FCM_SERVER_KEY}` },
          body: JSON.stringify({ registration_ids: tokens, notification: { title, body }, data: { type: 'price_drop', deal_id: deal.id } }),
        });
        if (!res.ok) logger.warn('price-drop: FCM rejected', { status: res.status, deal_id: deal.id });
      } else {
        logger.info('price-drop: FCM not configured or no tokens, message logged only', { title, body });
      }
      await query(
        `UPDATE price_drop_alerts SET last_notified_at = NOW(), last_notified_price = $2 WHERE id = $1`,
        [alert.id, curr],
      );
      await awardPoints(alert.user_id, 'price_drop', `price_drop:${deal.id}`, { dealId: deal.id });
      alertsSent += 1;
    }
  }
  logger.info('price snapshot pass', { deals_checked: deals.rows.length, prices_recorded: pricesRecorded, drops_found: dropsFound, alerts_sent: alertsSent });
  return { deals_checked: deals.rows.length, prices_recorded: pricesRecorded, drops_found: dropsFound, alerts_sent: alertsSent };
}
