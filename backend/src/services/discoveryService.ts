import { query } from '../config/db.js';
import { notFound } from '../utils/errors.js';
import { toGeographyPoint } from '../utils/geo.js';
import { getDealById, type DealListItem } from './dealsService.js';

/**
 * خوارزمية التوصيات — نقاط موضحة في الكود (لا صندوق أسود):
 *   +30  فئة العرض ضمن اهتمامات المستخدم المعلنة (users.interests)
 *   +15  فئة العرض ضمن فئات صوّت عليها أو حفظها المستخدم سابقاً
 *   +20  للعرض فرع في مدينته المفضلة · +10 إن كان في حيّه المفضل
 *   + خصم% × 0.30  ·  + مصداقية المتجر × 4  ·  + حداثة (≤7 أيام: 10، ≤30 يوماً: 5)
 *   + شعبية: LEAST(10, أصوات صحيحة × 0.5 + مشاهدات ÷ 200)
 *   + قرب (عند تمرير lat/lng): ≤2 كم: 15، ≤5 كم: 8
 * الضيف (بلا تسجيل) يحصل على النقاط العامة فقط (خصم + مصداقية + حداثة + شعبية).
 * العروض المنتهية والمرفوضة مستبعدة أصلاً بشرط status='active'.
 */
export async function getRecommended(
  userId: string | undefined,
  opts: { page: number; limit: number; lat?: number; lng?: number },
): Promise<{ items: Array<DealListItem & { recommendation_score: number }>; total: number }> {
  const params: unknown[] = [];
  const add = (v: unknown): string => { params.push(v); return `$${params.length}`; };

  // userParam / pointParam هما نصا الـ placeholder الجاهزان ($1, $2…) أو 'NULL' للضيف.
  const userParam = userId ? add(userId) : 'NULL';
  const hasGeo = opts.lat !== undefined && opts.lng !== undefined;
  const point = hasGeo ? toGeographyPoint(opts.lat as number, opts.lng as number) : null;
  const pointParam = hasGeo ? add(point) : 'NULL';

  const scoreSql = `
    (CASE WHEN ${userParam} IS NOT NULL AND d.category_id = ANY(
       (SELECT ARRAY(SELECT jsonb_array_elements_text(COALESCE(interests, '[]'::jsonb))::uuid)
        FROM users WHERE id = ${userParam})
     ) THEN 30 ELSE 0 END
   + CASE WHEN ${userParam} IS NOT NULL AND d.category_id IN (
       SELECT DISTINCT category_id FROM deals WHERE id IN (
         SELECT deal_id FROM deal_votes WHERE user_id = ${userParam}
         UNION SELECT deal_id FROM saved_deals WHERE user_id = ${userParam})
     ) THEN 15 ELSE 0 END
   + CASE WHEN ${userParam} IS NOT NULL AND EXISTS (
       SELECT 1 FROM store_branches b JOIN users u ON u.id = ${userParam}
       WHERE b.store_id = d.store_id AND b.city_id = u.preferred_city_id) THEN 20 ELSE 0 END
   + CASE WHEN ${userParam} IS NOT NULL AND EXISTS (
       SELECT 1 FROM store_branches b JOIN users u ON u.id = ${userParam}
       WHERE b.store_id = d.store_id AND b.district_id = u.preferred_district_id) THEN 10 ELSE 0 END
   + d.discount_percentage * 0.30
   + s.credibility_score * 4
   + CASE WHEN d.created_at >= NOW() - INTERVAL '7 days' THEN 10
          WHEN d.created_at >= NOW() - INTERVAL '30 days' THEN 5 ELSE 0 END
   + LEAST(10, d.valid_votes_count * 0.5 + d.views_count / 200.0)
   + CASE WHEN ${hasGeo ? 'TRUE' : 'FALSE'} THEN
       CASE WHEN (SELECT ST_Distance(b.location, ST_GeogFromText(${pointParam})) FROM store_branches b
                 WHERE b.store_id = d.store_id AND b.is_active = true
                 ORDER BY b.location <-> ST_GeogFromText(${pointParam}) LIMIT 1) <= 2000 THEN 15
            WHEN (SELECT ST_Distance(b.location, ST_GeogFromText(${pointParam})) FROM store_branches b
                 WHERE b.store_id = d.store_id AND b.is_active = true
                 ORDER BY b.location <-> ST_GeogFromText(${pointParam}) LIMIT 1) <= 5000 THEN 8
            ELSE 0 END
     ELSE 0 END)`;

  const totalRes = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()`,
  );
  const limitPh = `$${params.length + 1}`;
  const offsetPh = `$${params.length + 2}`;
  const listParams = [...params, opts.limit, (opts.page - 1) * opts.limit];
  const rows = await query<DealListItem & { recommendation_score: number }>(
    `SELECT d.id, d.store_id, s.name_ar AS store_name_ar, s.logo_url AS store_logo_url,
       (s.verification_status = 'verified') AS store_verified, s.credibility_score,
       d.category_id, d.title_ar, d.description_ar, d.images, d.deal_type,
       d.original_price, d.discounted_price, d.discount_percentage, d.promo_code, d.tags,
       d.status, d.is_featured, d.expires_at, d.views_count, d.valid_votes_count, d.expired_votes_count,
       NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar,
       ${scoreSql} AS recommendation_score
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
     ORDER BY recommendation_score DESC, d.created_at DESC
     LIMIT ${limitPh} OFFSET ${offsetPh}`,
    listParams,
  );
  return { items: rows.rows, total: Number(totalRes.rows[0]?.total ?? 0) };
}

/**
 * الترند خلال 24 ساعة — من أحداث حقيقية مسجلة بزمنها، لا من عدادات تراكمية:
 * score = 10 × أصوات صحيحة (24س) + 5 × تعليقات (24س) + 0.05 × نسخ أكواد
 *         + 0.01 × مشاهدات (مرجّح ضعيفاً لأنه تراكمي).
 * العروض بلا أي نشاط خلال 24 ساعة لا تظهر؛ وإن لم يوجد أي نشاط أصلاً
 * يعود الترند لأعلى العروض تفاعلاً إجمالاً (fallback موثق).
 */
export async function getTrending(page: number, limit: number): Promise<{ items: Array<DealListItem & { trend_score: number }>; total: number; window: string }> {
  const rows = await query<DealListItem & { trend_score: number }>(
    `SELECT d.id, d.store_id, s.name_ar AS store_name_ar, s.logo_url AS store_logo_url,
       (s.verification_status = 'verified') AS store_verified, s.credibility_score,
       d.category_id, d.title_ar, d.description_ar, d.images, d.deal_type,
       d.original_price, d.discounted_price, d.discount_percentage, d.promo_code, d.tags,
       d.status, d.is_featured, d.expires_at, d.views_count, d.valid_votes_count, d.expired_votes_count,
       NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar,
       (10 * COALESCE(v.votes_24h, 0) + 5 * COALESCE(c.comments_24h, 0)
        + 0.05 * d.code_copies_count + 0.01 * d.views_count) AS trend_score
     FROM deals d JOIN stores s ON s.id = d.store_id
     LEFT JOIN (SELECT deal_id, COUNT(*) AS votes_24h FROM deal_votes
                WHERE vote_type = 'valid' AND created_at >= NOW() - INTERVAL '24 hours' GROUP BY deal_id) v
       ON v.deal_id = d.id
     LEFT JOIN (SELECT deal_id, COUNT(*) AS comments_24h FROM deal_comments
                WHERE created_at >= NOW() - INTERVAL '24 hours' GROUP BY deal_id) c
       ON c.deal_id = d.id
     WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
       AND (COALESCE(v.votes_24h, 0) + COALESCE(c.comments_24h, 0) > 0)
     ORDER BY trend_score DESC, d.created_at DESC
     LIMIT $1 OFFSET $2`,
    [limit, (page - 1) * limit],
  );
  if (rows.rows.length > 0) {
    const total = await query<{ total: string }>(
      `SELECT COUNT(*)::text AS total FROM deals d
       WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
         AND (EXISTS (SELECT 1 FROM deal_votes v WHERE v.deal_id = d.id AND v.vote_type = 'valid' AND v.created_at >= NOW() - INTERVAL '24 hours')
           OR EXISTS (SELECT 1 FROM deal_comments c WHERE c.deal_id = d.id AND c.created_at >= NOW() - INTERVAL '24 hours'))`,
    );
    return { items: rows.rows, total: Number(total.rows[0]?.total ?? rows.rows.length), window: '24h' };
  }
  // Fallback: لا نشاط خلال 24 ساعة — أعلى العروض تفاعلاً إجمالاً.
  const fb = await query<DealListItem & { trend_score: number }>(
    `SELECT d.id, d.store_id, s.name_ar AS store_name_ar, s.logo_url AS store_logo_url,
       (s.verification_status = 'verified') AS store_verified, s.credibility_score,
       d.category_id, d.title_ar, d.description_ar, d.images, d.deal_type,
       d.original_price, d.discounted_price, d.discount_percentage, d.promo_code, d.tags,
       d.status, d.is_featured, d.expires_at, d.views_count, d.valid_votes_count, d.expired_votes_count,
       NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar,
       (d.valid_votes_count * 10 + d.code_copies_count * 0.05 + d.views_count * 0.01) AS trend_score
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
     ORDER BY trend_score DESC, d.created_at DESC
     LIMIT $1 OFFSET $2`,
    [limit, (page - 1) * limit],
  );
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM deals WHERE status = 'active' AND expires_at > NOW() AND starts_at <= NOW()`,
  );
  return { items: fb.rows, total: Number(total.rows[0]?.total ?? 0), window: 'all_time_fallback' };
}

/** بحث بالباركود: يطابق qr_barcode_value أولاً، ثم promo_code (غير حساس لحالة الأحرف). */
export async function getDealByBarcode(code: string, userId?: string): Promise<ReturnType<typeof getDealById>> {
  const trimmed = code.trim();
  const res = await query<{ id: string }>(
    `SELECT id FROM deals
     WHERE status = 'active' AND expires_at > NOW() AND starts_at <= NOW()
       AND (qr_barcode_value = $1 OR UPPER(promo_code) = UPPER($1))
     ORDER BY CASE WHEN qr_barcode_value = $1 THEN 0 ELSE 1 END, created_at DESC LIMIT 1`,
    [trimmed],
  );
  const row = res.rows[0];
  if (!row) throw notFound('العرض بهذا الباركود');
  return getDealById(row.id, userId);
}

export interface CompareItem {
  id: string;
  title_ar: string;
  store_name_ar: string;
  store_verified: boolean;
  credibility_score: string;
  discounted_price: string | null;
  original_price: string | null;
  discount_percentage: number;
  promo_code: string | null;
  deal_type: string;
  expires_at: string;
  views_count: number;
  valid_votes_count: number;
  distance_meters: number | null;
  savings: number | null;
}

/** مقارنة منظمة لعرضين حتى 4 عروض + الأفضل في كل محور. */
export async function compareDeals(
  ids: string[],
  lat?: number,
  lng?: number,
): Promise<{ items: CompareItem[]; best: { lowest_price: string | null; highest_discount: string | null; nearest: string | null; highest_credibility: string | null } }> {
  const hasGeo = lat !== undefined && lng !== undefined;
  const point = hasGeo ? toGeographyPoint(lat as number, lng as number) : null;
  const rows = await query<CompareItem>(
    `SELECT d.id, d.title_ar, s.name_ar AS store_name_ar,
       (s.verification_status = 'verified') AS store_verified, s.credibility_score,
       d.discounted_price, d.original_price, d.discount_percentage, d.promo_code, d.deal_type,
       d.expires_at, d.views_count, d.valid_votes_count,
       ${hasGeo ? `(SELECT ST_Distance(b.location, ST_GeogFromText($2)) FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true ORDER BY b.location <-> ST_GeogFromText($2) LIMIT 1)` : 'NULL::double precision'} AS distance_meters,
       CASE WHEN d.original_price IS NOT NULL AND d.discounted_price IS NOT NULL
            THEN (d.original_price - d.discounted_price) ELSE NULL END AS savings
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.id = ANY($1::uuid[]) AND d.status = 'active' AND d.expires_at > NOW()
     ORDER BY d.discount_percentage DESC`,
    hasGeo ? [ids, point] : [ids],
  );
  if (rows.rows.length < 2) throw notFound('عرضان نشطان على الأقل للمقارنة');
  const items = rows.rows;
  const withPrice = items.filter((i) => i.discounted_price !== null);
  const lowest = withPrice.length > 0
    ? withPrice.reduce((a, b) => (Number(a.discounted_price) <= Number(b.discounted_price) ? a : b)).id
    : null;
  const highestDiscount = items.reduce((a, b) => (a.discount_percentage >= b.discount_percentage ? a : b)).id;
  const withDist = items.filter((i) => i.distance_meters !== null);
  const nearest = withDist.length > 0
    ? withDist.reduce((a, b) => ((a.distance_meters as number) <= (b.distance_meters as number) ? a : b)).id
    : null;
  const highestCred = items.reduce((a, b) => (Number(a.credibility_score) >= Number(b.credibility_score) ? a : b)).id;
  return { items, best: { lowest_price: lowest, highest_discount: highestDiscount, nearest, highest_credibility: highestCred } };
}
