import { randomUUID } from 'node:crypto';
import { query, withTx } from '../config/db.js';
import { ApiError, notFound, forbidden } from '../utils/errors.js';
import { toGeographyPoint } from '../utils/geo.js';
import { recordPrice, recordPriceNow } from './priceService.js';

function slugify(nameAr: string): string {
  const base = nameAr.trim().replace(/\s+/g, '-').replace(/[^\u0600-\u06FFa-zA-Z0-9-]/g, '');
  return `${base || 'store'}-${randomUUID().slice(0, 6)}`;
}

export async function registerStore(userId: string, input: {
  name_ar: string; name_en?: string; bio_ar?: string; category_id: string;
  website_url?: string; instagram_handle?: string; tiktok_handle?: string;
  snapchat_handle?: string; whatsapp_number?: string; logo_url?: string; cover_url?: string;
}): Promise<unknown> {
  const category = await query(`SELECT 1 FROM categories WHERE id = $1`, [input.category_id]);
  if (category.rowCount === 0) throw notFound('الفئة');
  const res = await query(
    `INSERT INTO stores (owner_user_id, name_ar, name_en, slug, bio_ar, category_id, website_url,
       instagram_handle, tiktok_handle, snapchat_handle, whatsapp_number, logo_url, cover_url)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
     RETURNING id, name_ar, slug, verification_status, created_at`,
    [userId, input.name_ar, input.name_en ?? null, slugify(input.name_ar), input.bio_ar ?? null,
     input.category_id, input.website_url ?? null, input.instagram_handle ?? null,
     input.tiktok_handle ?? null, input.snapchat_handle ?? null, input.whatsapp_number ?? null,
     input.logo_url ?? null, input.cover_url ?? null],
  );
  await query(`UPDATE users SET role = 'merchant' WHERE id = $1 AND role = 'shopper'`, [userId]);
  return res.rows[0];
}

async function assertOwnsStore(userId: string, storeId: string): Promise<void> {
  const res = await query<{ owner_user_id: string }>(`SELECT owner_user_id FROM stores WHERE id = $1`, [storeId]);
  const row = res.rows[0];
  if (!row) throw notFound('المتجر');
  if (row.owner_user_id !== userId) throw forbidden('هذا المتجر ليس لك');
}

export async function getDashboard(userId: string): Promise<unknown> {
  const stores = await query<{ id: string; name_ar: string; verification_status: string; credibility_score: string; total_deals_count: number }>(
    `SELECT id, name_ar, verification_status, credibility_score, total_deals_count FROM stores WHERE owner_user_id = $1 ORDER BY created_at DESC`,
    [userId],
  );
  const storeIds = stores.rows.map((s) => s.id);
  if (storeIds.length === 0) return { stores: [], totals: { views: 0, code_copies: 0, map_clicks: 0, active_deals: 0 }, deals: [] };
  const totals = await query<{ views: string; code_copies: string; map_clicks: string; active_deals: string }>(
    `SELECT COALESCE(SUM(views_count),0)::text AS views, COALESCE(SUM(code_copies_count),0)::text AS code_copies,
            COALESCE(SUM(map_clicks_count),0)::text AS map_clicks,
            COUNT(*) FILTER (WHERE status='active')::text AS active_deals
     FROM deals WHERE store_id = ANY($1::uuid[])`,
    [storeIds],
  );
  const deals = await query(
    `SELECT d.id, d.title_ar, d.status, d.discount_percentage, d.views_count, d.code_copies_count,
            d.map_clicks_count, d.valid_votes_count, d.expired_votes_count, d.expires_at, d.store_id
     FROM deals d WHERE d.store_id = ANY($1::uuid[]) ORDER BY d.created_at DESC LIMIT 50`,
    [storeIds],
  );
  return {
    stores: stores.rows,
    totals: {
      views: Number(totals.rows[0]?.views ?? 0),
      code_copies: Number(totals.rows[0]?.code_copies ?? 0),
      map_clicks: Number(totals.rows[0]?.map_clicks ?? 0),
      active_deals: Number(totals.rows[0]?.active_deals ?? 0),
    },
    deals: deals.rows,
  };
}

export async function createBranch(userId: string, input: {
  store_id: string; branch_name_ar: string; city_id: string; district_id?: string;
  street_name_ar?: string; formatted_address?: string; lat: number; lng: number;
  working_hours?: Record<string, string>; phone?: string;
}): Promise<unknown> {
  await assertOwnsStore(userId, input.store_id);
  const city = await query(`SELECT 1 FROM cities WHERE id = $1`, [input.city_id]);
  if (city.rowCount === 0) throw notFound('المدينة');
  const res = await query(
    `INSERT INTO store_branches (store_id, branch_name_ar, city_id, district_id, street_name_ar,
       formatted_address, location, working_hours, phone)
     VALUES ($1,$2,$3,$4,$5,$6,ST_GeogFromText($7),$8,$9)
     RETURNING id, branch_name_ar, city_id, district_id, street_name_ar, formatted_address, phone, created_at`,
    [input.store_id, input.branch_name_ar, input.city_id, input.district_id ?? null,
     input.street_name_ar ?? null, input.formatted_address ?? null,
     toGeographyPoint(input.lat, input.lng), JSON.stringify(input.working_hours ?? {}), input.phone ?? null],
  );
  return res.rows[0];
}

export interface CreateDealInput {
  store_id: string; category_id?: string; title_ar: string; description_ar: string;
  terms_ar: string; images: string[]; deal_type: 'in_store' | 'online' | 'both';
  original_price?: number; discounted_price?: number; discount_percentage: number;
  promo_code?: string; external_url?: string; applies_to_all_branches: boolean;
  branch_ids: string[]; tags: string[]; geo_push_enabled: boolean;
  geo_push_radius_meters: number; starts_at?: string; expires_at: string;
}

export async function createDeal(userId: string, input: CreateDealInput, opts: { status?: 'draft' | 'pending_review' | 'active' } = {}): Promise<unknown> {
  await assertOwnsStore(userId, input.store_id);
  if (input.category_id) {
    const cat = await query(`SELECT 1 FROM categories WHERE id = $1`, [input.category_id]);
    if (cat.rowCount === 0) throw notFound('الفئة');
  }
  if (input.branch_ids.length > 0) {
    const branches = await query<{ total: string }>(
      `SELECT COUNT(*)::text AS total FROM store_branches WHERE id = ANY($1::uuid[]) AND store_id = $2`,
      [input.branch_ids, input.store_id],
    );
    if (Number(branches.rows[0]?.total ?? 0) !== input.branch_ids.length) {
      throw new ApiError('VALIDATION_ERROR', 'بعض الفروع المحددة لا تتبع هذا المتجر');
    }
  }
  const status = opts.status ?? 'pending_review';
  const created = await withTx(async (client) => {
    const ins = await client.query(
      `INSERT INTO deals (store_id, created_by_user_id, category_id, title_ar, description_ar, terms_ar,
         images, deal_type, original_price, discounted_price, discount_percentage, promo_code,
         qr_barcode_value, external_url, applies_to_all_branches, tags, status,
         geo_push_enabled, geo_push_radius_meters, starts_at, expires_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21)
       RETURNING id, title_ar, status, discount_percentage, expires_at, created_at`,
      [input.store_id, userId, input.category_id ?? null, input.title_ar, input.description_ar,
       input.terms_ar, JSON.stringify(input.images), input.deal_type,
       input.original_price ?? null, input.discounted_price ?? null, input.discount_percentage,
       input.promo_code ?? null, `DEAL-${randomUUID().slice(0, 8).toUpperCase()}`, input.external_url ?? null,
       input.applies_to_all_branches, JSON.stringify(input.tags), status,
       input.geo_push_enabled, input.geo_push_radius_meters,
       input.starts_at ?? new Date().toISOString(), input.expires_at],
    );
    const row = ins.rows[0] as { id: string } | undefined;
    if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء العرض');
    // أول صف في سجل الأسعار — أساس تتبع الانخفاض والمقارنة التاريخية.
    if (input.discounted_price !== undefined) {
      await recordPrice(client, row.id, {
        discounted_price: input.discounted_price,
        original_price: input.original_price ?? null,
        discount_percentage: input.discount_percentage,
      }, 'deal_create');
    }
    if (!input.applies_to_all_branches) {
      for (const branchId of input.branch_ids) {
        await client.query(`INSERT INTO deal_branches (deal_id, branch_id) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [row.id, branchId]);
      }
    }
    return row;
  });
  return created;
}

export async function updateDeal(userId: string, dealId: string, patch: Partial<CreateDealInput>): Promise<unknown> {
  const deal = await query<{ store_id: string; status: string; discounted_price: string | null; original_price: string | null; discount_percentage: number }>(
    `SELECT store_id, status, discounted_price, original_price, discount_percentage FROM deals WHERE id = $1`, [dealId],
  );
  const row = deal.rows[0];
  if (!row) throw notFound('العرض');
  await assertOwnsStore(userId, row.store_id);
  if (row.status === 'expired') throw new ApiError('INVALID_STATE', 'لا يمكن تعديل عرض منتهٍ، أعد نشره كعرض جديد');
  const fields: string[] = [];
  const params: unknown[] = [];
  const push = (sql: string, value: unknown): void => { params.push(value); fields.push(`${sql} = $${params.length}`); };
  if (patch.title_ar !== undefined) push('title_ar', patch.title_ar);
  if (patch.description_ar !== undefined) push('description_ar', patch.description_ar);
  if (patch.terms_ar !== undefined) push('terms_ar', patch.terms_ar);
  if (patch.images !== undefined) push('images', JSON.stringify(patch.images));
  if (patch.deal_type !== undefined) push('deal_type', patch.deal_type);
  if (patch.original_price !== undefined) push('original_price', patch.original_price);
  if (patch.discounted_price !== undefined) push('discounted_price', patch.discounted_price);
  if (patch.discount_percentage !== undefined) push('discount_percentage', patch.discount_percentage);
  if (patch.promo_code !== undefined) push('promo_code', patch.promo_code);
  if (patch.external_url !== undefined) push('external_url', patch.external_url);
  if (patch.tags !== undefined) push('tags', JSON.stringify(patch.tags));
  if (patch.geo_push_enabled !== undefined) push('geo_push_enabled', patch.geo_push_enabled);
  if (patch.geo_push_radius_meters !== undefined) push('geo_push_radius_meters', patch.geo_push_radius_meters);
  if (patch.expires_at !== undefined) push('expires_at', patch.expires_at);
  // أي تعديل جوهري يعيد العرض للمراجعة
  push('status', 'pending_review');
  params.push(dealId);
  const res = await query(
    `UPDATE deals SET ${fields.join(', ')} WHERE id = $${params.length}
     RETURNING id, title_ar, status, discount_percentage, discounted_price, original_price, expires_at, updated_at`,
    params,
  );
  const updated = res.rows[0] as {
    id: string; discounted_price: string | null; original_price: string | null; discount_percentage: number;
  } | undefined;
  // أي تغيير فعلي في السعر يُسجَّل في سجل الأسعار (أساس تنبيهات الانخفاض).
  if (updated) {
    const priceChanged =
      (patch.discounted_price !== undefined && Number(row.discounted_price ?? NaN) !== patch.discounted_price) ||
      (patch.original_price !== undefined && Number(row.original_price ?? NaN) !== patch.original_price) ||
      (patch.discount_percentage !== undefined && row.discount_percentage !== patch.discount_percentage);
    if (priceChanged) {
      await recordPriceNow(updated.id, {
        discounted_price: updated.discounted_price ? Number(updated.discounted_price) : null,
        original_price: updated.original_price ? Number(updated.original_price) : null,
        discount_percentage: updated.discount_percentage,
      }, 'deal_update');
    }
  }
  return updated;
}

export async function setDealStatus(userId: string, dealId: string, status: 'paused' | 'active' | 'expired'): Promise<unknown> {
  const deal = await query<{ store_id: string }> (`SELECT store_id FROM deals WHERE id = $1`, [dealId]);
  const row = deal.rows[0];
  if (!row) throw notFound('العرض');
  await assertOwnsStore(userId, row.store_id);
  const res = await query(
    `UPDATE deals SET status = $1 WHERE id = $2 RETURNING id, title_ar, status`,
    [status, dealId],
  );
  return res.rows[0];
}

export async function promoteDeal(userId: string, dealId: string, input: {
  package_id: string; payment_source: 'apple_iap' | 'google_iap' | 'web_portal' | 'admin_grant'; transaction_ref?: string;
}): Promise<unknown> {
  const deal = await query<{ store_id: string; status: string }>(`SELECT store_id, status FROM deals WHERE id = $1`, [dealId]);
  const row = deal.rows[0];
  if (!row) throw notFound('العرض');
  await assertOwnsStore(userId, row.store_id);
  if (row.status !== 'active') throw new ApiError('INVALID_STATE', 'الترويج متاح للعروض النشطة فقط');
  const pkg = await query<{ id: string; type: string; duration_hours: number; is_active: boolean }>(
    `SELECT id, type, duration_hours, is_active FROM promotion_packages WHERE id = $1`, [input.package_id],
  );
  const pkgRow = pkg.rows[0];
  if (!pkgRow || !pkgRow.is_active) throw notFound('باقة الترويج');
  const result = await withTx(async (client) => {
    const promo = await client.query(
      `INSERT INTO merchant_promotions (store_id, deal_id, package_id, payment_source, transaction_ref, starts_at, ends_at)
       VALUES ($1,$2,$3,$4,$5,NOW(), NOW() + ($6 || ' hours')::interval)
       RETURNING id, starts_at, ends_at, status`,
      [row.store_id, dealId, pkgRow.id, input.payment_source, input.transaction_ref ?? null, String(pkgRow.duration_hours)],
    );
    if (pkgRow.type === 'featured_pin') {
      await client.query(
        `UPDATE deals SET is_featured = true, featured_until = NOW() + ($2 || ' hours')::interval WHERE id = $1`,
        [dealId, String(pkgRow.duration_hours)],
      );
    } else if (pkgRow.type === 'geo_push_boost') {
      await client.query(
        `UPDATE deals SET geo_push_enabled = true, geo_push_until = NOW() + ($2 || ' hours')::interval WHERE id = $1`,
        [dealId, String(pkgRow.duration_hours)],
      );
    }
    return promo.rows[0];
  });
  return result;
}

export async function listPackages(): Promise<unknown[]> {
  const res = await query(
    `SELECT id, name_ar, type, duration_hours, price_sar, apple_product_id, google_product_id
     FROM promotion_packages WHERE is_active = true ORDER BY price_sar`,
  );
  return res.rows;
}
