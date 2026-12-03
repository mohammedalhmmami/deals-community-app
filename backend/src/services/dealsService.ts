import { query, withTx } from '../config/db.js';
import { env } from '../config/env.js';
import { ApiError, notFound } from '../utils/errors.js';
import { toGeographyPoint, formatDistance } from '../utils/geo.js';
import type { DealsQuery, NearbyQuery } from './types.js';
import { awardPoints } from './pointsService.js';

export interface DealListItem {
  id: string;
  store_id: string;
  store_name_ar: string;
  store_logo_url: string | null;
  store_verified: boolean;
  credibility_score: string;
  category_id: string | null;
  title_ar: string;
  description_ar: string;
  images: unknown;
  deal_type: string;
  original_price: string | null;
  discounted_price: string | null;
  discount_percentage: number;
  promo_code: string | null;
  tags: unknown;
  status: string;
  is_featured: boolean;
  expires_at: string;
  views_count: number;
  valid_votes_count: number;
  expired_votes_count: number;
  distance_meters: number | null;
  district_name_ar: string | null;
  street_name_ar: string | null;
  is_saved?: boolean;
  my_vote?: string | null;
}

const DEAL_COLUMNS = `
  d.id, d.store_id, s.name_ar AS store_name_ar, s.logo_url AS store_logo_url,
  (s.verification_status = 'verified') AS store_verified, s.credibility_score,
  d.category_id, d.title_ar, d.description_ar, d.images, d.deal_type,
  d.original_price, d.discounted_price, d.discount_percentage, d.promo_code, d.tags,
  d.status, d.is_featured, d.expires_at, d.views_count, d.valid_votes_count, d.expired_votes_count`;

function sortClause(sort: string): string {
  switch (sort) {
    case 'highest_discount': return 'd.discount_percentage DESC, d.created_at DESC';
    case 'popular': return 'd.views_count DESC, d.valid_votes_count DESC';
    case 'ending_soon': return 'd.expires_at ASC';
    default: return 'd.is_featured DESC, d.created_at DESC';
  }
}

function buildDistanceSelect(hasGeo: boolean): string {
  if (!hasGeo) return 'NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar';
  return `(
    SELECT ST_Distance(b.location, ST_GeogFromText($LAT_LNG))
    FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true
    ORDER BY b.location <-> ST_GeogFromText($LAT_LNG) LIMIT 1
  ) AS distance_meters,
  (SELECT di.name_ar FROM store_branches b2 JOIN districts di ON di.id = b2.district_id
   WHERE b2.store_id = d.store_id AND b2.is_active = true
   ORDER BY b2.location <-> ST_GeogFromText($LAT_LNG) LIMIT 1) AS district_name_ar,
  (SELECT b3.street_name_ar FROM store_branches b3
   WHERE b3.store_id = d.store_id AND b3.is_active = true
   ORDER BY b3.location <-> ST_GeogFromText($LAT_LNG) LIMIT 1) AS street_name_ar`;
}

export async function listDeals(q: DealsQuery, userId?: string): Promise<{ items: DealListItem[]; total: number }> {
  const params: unknown[] = [];
  const where: string[] = [`d.status = 'active'`, `d.expires_at > NOW()`, `d.starts_at <= NOW()`];
  const add = (v: unknown): string => { params.push(v); return `$${params.length}`; };

  if (q.category) where.push(`d.category_id = ${add(q.category)}`);
  if (q.deal_type) where.push(`d.deal_type = ${add(q.deal_type)}`);
  if (q.min_discount !== undefined) where.push(`d.discount_percentage >= ${add(q.min_discount)}`);
  if (q.verified_only) where.push(`s.verification_status = 'verified'`);
  if (q.search) {
    const term = `%${q.search}%`;
    where.push(`(d.title_ar ILIKE ${add(term)} OR d.description_ar ILIKE ${add(term)} OR s.name_ar ILIKE ${add(term)})`);
  }
  const hasGeo = q.lat !== undefined && q.lng !== undefined;
  if (q.city) {
    where.push(`EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.city_id = ${add(q.city)})`);
  }
  if (q.district) {
    where.push(`EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.district_id = ${add(q.district)})`);
  }
  if (hasGeo) {
    const point = toGeographyPoint(q.lat as number, q.lng as number);
    where.push(`EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true
      AND ST_DWithin(b.location, ST_GeogFromText(${add(point)}), ${add(q.radius ?? 5000)}))`);
  }
  const whereSql = where.join(' AND ');
  const countRes = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM deals d JOIN stores s ON s.id = d.store_id WHERE ${whereSql}`,
    params,
  );
  const total = Number(countRes.rows[0]?.total ?? 0);

  // Distance select needs the geography point as a named placeholder; rebuild with real params.
  const geoPoint = hasGeo ? toGeographyPoint(q.lat as number, q.lng as number) : null;
  const distSql = hasGeo
    ? buildDistanceSelect(true).replaceAll('$LAT_LNG', add(geoPoint))
    : buildDistanceSelect(false);
  const listParams = [...params];
  const limitPh = `$${listParams.length + 1}`;
  const offsetPh = `$${listParams.length + 2}`;
  listParams.push(q.limit, (q.page - 1) * q.limit);

  const rows = await query<DealListItem>(
    `SELECT ${DEAL_COLUMNS}, ${distSql}
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE ${whereSql}
     ORDER BY ${sortClause(q.sort)}
     LIMIT ${limitPh} OFFSET ${offsetPh}`,
    listParams,
  );
  let items = rows.rows;
  if (userId) {
    const ids = items.map((i) => i.id);
    if (ids.length > 0) {
      const saved = await query<{ deal_id: string }>(
        `SELECT deal_id FROM saved_deals WHERE user_id = $1 AND deal_id = ANY($2::uuid[])`,
        [userId, ids],
      );
      const votes = await query<{ deal_id: string; vote_type: string }>(
        `SELECT deal_id, vote_type FROM deal_votes WHERE user_id = $1 AND deal_id = ANY($2::uuid[])`,
        [userId, ids],
      );
      const savedSet = new Set(saved.rows.map((r) => r.deal_id));
      const voteMap = new Map(votes.rows.map((r) => [r.deal_id, r.vote_type]));
      items = items.map((i) => ({ ...i, is_saved: savedSet.has(i.id), my_vote: voteMap.get(i.id) ?? null }));
    }
  }
  return { items, total };
}

export async function listNearbyDeals(q: NearbyQuery, userId?: string): Promise<{ items: DealListItem[]; total: number }> {
  const point = toGeographyPoint(q.lat, q.lng);
  const params: unknown[] = [point, q.radius, q.limit, (q.page - 1) * q.limit];
  const extra: string[] = [];
  if (q.category) { params.push(q.category); extra.push(`AND d.category_id = $${params.length}`); }
  if (q.min_discount !== undefined) { params.push(q.min_discount); extra.push(`AND d.discount_percentage >= $${params.length}`); }
  // ST_DWithin uses the GIST index on store_branches.location; ST_Distance orders by true distance.
  const rows = await query<DealListItem>(
    `SELECT ${DEAL_COLUMNS},
       (SELECT ST_Distance(b.location, ST_GeogFromText($1)) FROM store_branches b
        WHERE b.store_id = d.store_id AND b.is_active = true
        ORDER BY b.location <-> ST_GeogFromText($1) LIMIT 1) AS distance_meters,
       (SELECT di.name_ar FROM store_branches b2 JOIN districts di ON di.id = b2.district_id
        WHERE b2.store_id = d.store_id AND b2.is_active = true
        ORDER BY b2.location <-> ST_GeogFromText($1) LIMIT 1) AS district_name_ar,
       (SELECT b3.street_name_ar FROM store_branches b3
        WHERE b3.store_id = d.store_id AND b3.is_active = true
        ORDER BY b3.location <-> ST_GeogFromText($1) LIMIT 1) AS street_name_ar
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status = 'active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
       ${extra.join(' ')}
       AND EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true
         AND ST_DWithin(b.location, ST_GeogFromText($1), $2))
     ORDER BY distance_meters ASC
     LIMIT $3 OFFSET $4`,
    params,
  );
  // Count query re-binds the same filters with its own placeholder numbers.
  const countParams: unknown[] = [point, q.radius];
  const countExtra: string[] = [];
  if (q.category) { countParams.push(q.category); countExtra.push(`AND d.category_id = $${countParams.length}`); }
  if (q.min_discount !== undefined) { countParams.push(q.min_discount); countExtra.push(`AND d.discount_percentage >= $${countParams.length}`); }
  const count = await query<{ total: string }>(
    `SELECT COUNT(DISTINCT d.id)::text AS total FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status='active' AND d.expires_at > NOW() AND d.starts_at <= NOW()
       ${countExtra.join(' ')}
       AND EXISTS (SELECT 1 FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true
         AND ST_DWithin(b.location, ST_GeogFromText($1), $2))`,
    countParams,
  );
  void userId;
  return { items: rows.rows, total: Number(count.rows[0]?.total ?? rows.rows.length) };
}

export interface DealDetail extends DealListItem {
  terms_ar: string;
  external_url: string | null;
  qr_barcode_value: string | null;
  code_copies_count: number;
  map_clicks_count: number;
  external_clicks_count: number;
  store_bio_ar: string | null;
  branches: Array<{
    id: string; branch_name_ar: string; city_id: string | null; district_id: string | null;
    street_name_ar: string | null; formatted_address: string | null;
    lat: number; lng: number; distance_meters: number | null; distance_text: string; phone: string | null;
  }>;
}

export async function getDealById(id: string, userId?: string, lat?: number, lng?: number): Promise<DealDetail> {
  const hasGeo = lat !== undefined && lng !== undefined;
  const point = hasGeo ? toGeographyPoint(lat, lng) : null;
  const res = await query<DealDetail>(
    `SELECT ${DEAL_COLUMNS}, d.terms_ar, d.external_url, d.qr_barcode_value,
       d.code_copies_count, d.map_clicks_count, d.external_clicks_count, s.bio_ar AS store_bio_ar,
       ${hasGeo ? `(SELECT ST_Distance(b.location, ST_GeogFromText($2)) FROM store_branches b WHERE b.store_id = d.store_id AND b.is_active = true ORDER BY b.location <-> ST_GeogFromText($2) LIMIT 1)` : 'NULL::double precision'} AS distance_meters,
       NULL::text AS district_name_ar, NULL::text AS street_name_ar
     FROM deals d JOIN stores s ON s.id = d.store_id WHERE d.id = $1`,
    hasGeo ? [id, point] : [id],
  );
  const deal = res.rows[0];
  if (!deal) throw notFound('العرض');
  const branches = await query<{
    id: string; branch_name_ar: string; city_id: string | null; district_id: string | null;
    street_name_ar: string | null; formatted_address: string | null; lat: number; lng: number;
    distance_meters: number | null; phone: string | null;
  }>(
    hasGeo
      ? `SELECT id, branch_name_ar, city_id, district_id, street_name_ar, formatted_address,
           ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lng,
           ST_Distance(location, ST_GeogFromText($2)) AS distance_meters, phone
         FROM store_branches WHERE store_id = $1 AND is_active = true
           AND ( $3::boolean OR TRUE )
         ORDER BY location <-> ST_GeogFromText($2)`
      : `SELECT id, branch_name_ar, city_id, district_id, street_name_ar, formatted_address,
           ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lng,
           NULL::double precision AS distance_meters, phone
         FROM store_branches WHERE store_id = $1 AND is_active = true`,
    hasGeo ? [deal.store_id, point, true] : [deal.store_id],
  );
  const isSaved = userId
    ? (await query(`SELECT 1 FROM saved_deals WHERE user_id = $1 AND deal_id = $2`, [userId, id])).rowCount === 1
    : false;
  const myVote = userId
    ? (await query<{ vote_type: string }>(`SELECT vote_type FROM deal_votes WHERE user_id = $1 AND deal_id = $2`, [userId, id])).rows[0]?.vote_type ?? null
    : null;
  return {
    ...deal,
    is_saved: isSaved,
    my_vote: myVote,
    branches: branches.rows.map((b) => ({ ...b, distance_text: formatDistance(b.distance_meters) })),
  };
}

const TRACK_COLUMN: Record<string, string> = {
  view: 'views_count',
  copy_code: 'code_copies_count',
  map_click: 'map_clicks_count',
  external_click: 'external_clicks_count',
};

/**
 * Atomic counter increment. Views are deduped per user+deal for 60s at the
 * route layer via Idempotency-Key; copy/redeem also writes coupon history.
 */
export async function trackDeal(
  dealId: string,
  type: 'view' | 'copy_code' | 'map_click' | 'external_click',
  userId?: string,
): Promise<{ views_count: number; code_copies_count: number; map_clicks_count: number; external_clicks_count: number }> {
  const column = TRACK_COLUMN[type];
  if (!column) throw new ApiError('VALIDATION_ERROR', 'نوع التتبع غير صالح');
  const updated = await withTx(async (client) => {
    const res = await client.query<{ views_count: number; code_copies_count: number; map_clicks_count: number; external_clicks_count: number }>(
      `UPDATE deals SET ${column} = ${column} + 1 WHERE id = $1 RETURNING views_count, code_copies_count, map_clicks_count, external_clicks_count`,
      [dealId],
    );
    const row = res.rows[0];
    if (!row) throw notFound('العرض');
    if (userId && (type === 'copy_code' || type === 'map_click')) {
      await client.query(
        `INSERT INTO user_coupon_history (user_id, deal_id, action_type) VALUES ($1, $2, $3)`,
        [userId, dealId, type === 'copy_code' ? 'copied' : 'redeemed'],
      );
    }
    return row;
  });
  return updated;
}

export async function voteDeal(
  dealId: string,
  userId: string,
  voteType: 'valid' | 'expired_or_fake',
): Promise<{ valid_votes_count: number; expired_votes_count: number; status: string; my_vote: string; points_awarded: number }> {
  const deal = await query<{ status: string }>(`SELECT status FROM deals WHERE id = $1`, [dealId]);
  if (!deal.rows[0]) throw notFound('العرض');
  // هل سبق للمستخدم التصويت؟ النقاط (+5) تُمنح لأول تصويت صحيح فقط.
  const priorVote = await query<{ vote_type: string }>(
    `SELECT vote_type FROM deal_votes WHERE deal_id = $1 AND user_id = $2`, [dealId, userId],
  );
  const isFirstValidVote = priorVote.rowCount === 0 && voteType === 'valid';
  // One vote per user per deal — enforced by UNIQUE(deal_id,user_id); upsert changes the vote.
  const result = await withTx(async (client) => {
    await client.query(
      `INSERT INTO deal_votes (deal_id, user_id, vote_type) VALUES ($1, $2, $3)
       ON CONFLICT (deal_id, user_id) DO UPDATE SET vote_type = EXCLUDED.vote_type`,
      [dealId, userId, voteType],
    );
    const counts = await client.query<{ valid_votes_count: number; expired_votes_count: number; status: string }>(
      `SELECT valid_votes_count, expired_votes_count, status FROM deals WHERE id = $1`,
      [dealId],
    );
    const row = counts.rows[0];
    if (!row) throw notFound('العرض');
    // Auto-flag: expired_or_fake votes >= threshold moves the deal to pending_review for a human.
    if (row.expired_votes_count >= env.VOTE_AUTO_FLAG_THRESHOLD && row.status === 'active') {
      await client.query(`UPDATE deals SET status = 'pending_review' WHERE id = $1`, [dealId]);
      row.status = 'pending_review';
    }
    return row;
  });
  // النقاط تُمنح بعد نجاح التصويت؛ dedupe في points_ledger يحمي من التكرار.
  const points = isFirstValidVote
    ? await awardPoints(userId, 'vote_valid', `vote:${dealId}`, { dealId })
    : { awarded: false, points: 0, balance: 0 };
  return { ...result, my_vote: voteType, points_awarded: points.points };
}

export async function listComments(dealId: string, page: number, limit: number): Promise<{ items: unknown[]; total: number }> {
  const exists = await query(`SELECT 1 FROM deals WHERE id = $1`, [dealId]);
  if (exists.rowCount === 0) throw notFound('العرض');
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM deal_comments WHERE deal_id = $1 AND is_hidden = false`, [dealId],
  );
  const rows = await query(
    `SELECT c.id, c.content, c.created_at, u.id AS user_id, u.full_name, u.avatar_url
     FROM deal_comments c JOIN users u ON u.id = c.user_id
     WHERE c.deal_id = $1 AND c.is_hidden = false
     ORDER BY c.created_at DESC LIMIT $2 OFFSET $3`,
    [dealId, limit, (page - 1) * limit],
  );
  return { items: rows.rows, total: Number(total.rows[0]?.total ?? 0) };
}

export async function addComment(dealId: string, userId: string, content: string): Promise<unknown> {
  const exists = await query(`SELECT 1 FROM deals WHERE id = $1`, [dealId]);
  if (exists.rowCount === 0) throw notFound('العرض');
  const res = await query(
    `INSERT INTO deal_comments (deal_id, user_id, content) VALUES ($1, $2, $3)
     RETURNING id, content, created_at`,
    [dealId, userId, content],
  );
  return res.rows[0];
}

export async function saveDeal(dealId: string, userId: string, saved: boolean): Promise<{ saved: boolean }> {
  const exists = await query(`SELECT 1 FROM deals WHERE id = $1`, [dealId]);
  if (exists.rowCount === 0) throw notFound('العرض');
  if (saved) {
    const ins = await query(
      `INSERT INTO saved_deals (user_id, deal_id) VALUES ($1, $2) ON CONFLICT DO NOTHING`, [userId, dealId],
    );
    // +2 نقطة لأول حفظ فقط (rowCount=1 يعني إدراجاً جديداً، لا تكراراً).
    if ((ins.rowCount ?? 0) === 1) {
      await awardPoints(userId, 'save', `save:${dealId}`, { dealId });
    }
  } else {
    await query(`DELETE FROM saved_deals WHERE user_id = $1 AND deal_id = $2`, [userId, dealId]);
  }
  return { saved };
}

export async function listSavedDeals(userId: string, page: number, limit: number): Promise<{ items: DealListItem[]; total: number }> {
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM saved_deals WHERE user_id = $1`, [userId],
  );
  const rows = await query<DealListItem>(
    `SELECT ${DEAL_COLUMNS}, NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar, TRUE AS is_saved
     FROM saved_deals sd JOIN deals d ON d.id = sd.deal_id JOIN stores s ON s.id = d.store_id
     WHERE sd.user_id = $1 ORDER BY sd.created_at DESC LIMIT $2 OFFSET $3`,
    [userId, limit, (page - 1) * limit],
  );
  return { items: rows.rows, total: Number(total.rows[0]?.total ?? 0) };
}
