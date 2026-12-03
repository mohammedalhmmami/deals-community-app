import { query } from '../config/db.js';
import { notFound } from '../utils/errors.js';

/**
 * إحصاءات التاجر المتقدمة — كلها من بيانات حقيقية:
 * - منحنى 7 أيام: فرق يومي بين لقطات deal_daily_stats (لا تقدير؛ الأيام
 *   بلا لقطة تُحسب 0 مشاهدات جديدة، وأول لقطة تُقاس من الصفر).
 * - أفضل عرض: الأعلى تفاعلاً (مشاهدات + 10×أصوات صحيحة + 5×نسخ أكواد).
 * - مصادر النقرات: تفكيك العدادات الحقيقية (نسخ كود / نقرات خريطة / نقرات خارجية).
 * - توزيع الأصوات: صحيح مقابل منتهٍ/مزيّف.
 */
export async function getAdvancedDashboard(userId: string, storeId?: string): Promise<unknown> {
  const stores = await query<{ id: string; name_ar: string }>(
    storeId
      ? `SELECT id, name_ar FROM stores WHERE id = $1 AND owner_user_id = $2`
      : `SELECT id, name_ar FROM stores WHERE owner_user_id = $1 ORDER BY created_at DESC`,
    storeId ? [storeId, userId] : [userId],
  );
  if (storeId && stores.rows.length === 0) throw notFound('المتجر');
  if (stores.rows.length === 0) {
    return {
      stores: [], totals: { views: 0, code_copies: 0, map_clicks: 0, external_clicks: 0, active_deals: 0 },
      views_curve_7d: [], best_deal: null, click_sources: { code_copies: 0, map_clicks: 0, external_clicks: 0 },
      votes_split: { valid: 0, expired_or_fake: 0 },
    };
  }
  const storeIds = stores.rows.map((s) => s.id);

  const totals = await query<{ views: string; code_copies: string; map_clicks: string; external_clicks: string; active_deals: string; valid_votes: string; expired_votes: string }>(
    `SELECT COALESCE(SUM(views_count),0)::text AS views,
            COALESCE(SUM(code_copies_count),0)::text AS code_copies,
            COALESCE(SUM(map_clicks_count),0)::text AS map_clicks,
            COALESCE(SUM(external_clicks_count),0)::text AS external_clicks,
            COUNT(*) FILTER (WHERE status='active')::text AS active_deals,
            COALESCE(SUM(valid_votes_count),0)::text AS valid_votes,
            COALESCE(SUM(expired_votes_count),0)::text AS expired_votes
     FROM deals WHERE store_id = ANY($1::uuid[])`,
    [storeIds],
  );
  const t = totals.rows[0];

  // منحنى 7 أيام: آخر 7 تواريخ تقويمية، والفرق اليومي من لقطات اليوم السابق.
  const curve = await query<{ stat_date: string; views: number; code_copies: number; map_clicks: number }>(
    `WITH days AS (
       SELECT (CURRENT_DATE - gs)::date AS d FROM generate_series(0, 6) gs
     ),
     daily AS (
       SELECT stat_date, SUM(views_count) AS views, SUM(code_copies_count) AS code_copies,
              SUM(map_clicks_count) AS map_clicks
       FROM deal_daily_stats
       WHERE deal_id IN (SELECT id FROM deals WHERE store_id = ANY($1::uuid[]))
       GROUP BY stat_date
     ),
     with_prev AS (
       SELECT d.d, COALESCE(daily.views, 0) AS cum_views,
              COALESCE(LAG(daily.views) OVER (ORDER BY d.d), 0) AS prev_views,
              COALESCE(daily.code_copies, 0) AS cum_copies,
              COALESCE(LAG(daily.code_copies) OVER (ORDER BY d.d), 0) AS prev_copies,
              COALESCE(daily.map_clicks, 0) AS cum_map,
              COALESCE(LAG(daily.map_clicks) OVER (ORDER BY d.d), 0) AS prev_map
       FROM days d LEFT JOIN daily ON daily.stat_date = d.d
     )
     SELECT d AS stat_date,
            GREATEST(cum_views - prev_views, 0)::int AS views,
            GREATEST(cum_copies - prev_copies, 0)::int AS code_copies,
            GREATEST(cum_map - prev_map, 0)::int AS map_clicks
     FROM with_prev ORDER BY d ASC`,
    [storeIds],
  );

  const best = await query(
    `SELECT d.id, d.title_ar, d.status, d.discount_percentage, d.views_count,
            d.code_copies_count, d.map_clicks_count, d.valid_votes_count,
            (d.views_count + d.valid_votes_count * 10 + d.code_copies_count * 5) AS engagement_score
     FROM deals d WHERE d.store_id = ANY($1::uuid[])
     ORDER BY engagement_score DESC LIMIT 1`,
    [storeIds],
  );
  return {
    stores: stores.rows,
    totals: {
      views: Number(t?.views ?? 0),
      code_copies: Number(t?.code_copies ?? 0),
      map_clicks: Number(t?.map_clicks ?? 0),
      external_clicks: Number(t?.external_clicks ?? 0),
      active_deals: Number(t?.active_deals ?? 0),
    },
    views_curve_7d: curve.rows,
    best_deal: best.rows[0] ?? null,
    click_sources: {
      code_copies: Number(t?.code_copies ?? 0),
      map_clicks: Number(t?.map_clicks ?? 0),
      external_clicks: Number(t?.external_clicks ?? 0),
    },
    votes_split: {
      valid: Number(t?.valid_votes ?? 0),
      expired_or_fake: Number(t?.expired_votes ?? 0),
    },
  };
}
