import { query } from '../config/db.js';
import { notFound, forbidden, ApiError } from '../utils/errors.js';

export interface CollectionRow {
  id: string;
  user_id: string;
  name_ar: string;
  description: string | null;
  is_public: boolean;
  deals_count: number;
  created_at: string;
  updated_at: string;
}

const COLLECTION_SELECT = `
  SELECT c.id, c.user_id, c.name_ar, c.description, c.is_public, c.created_at, c.updated_at,
         (SELECT COUNT(*)::int FROM collection_deals cd WHERE cd.collection_id = c.id) AS deals_count
  FROM collections c`;

export async function listCollections(userId: string): Promise<CollectionRow[]> {
  const res = await query<CollectionRow>(`${COLLECTION_SELECT} WHERE c.user_id = $1 ORDER BY c.created_at DESC`, [userId]);
  return res.rows;
}

export async function createCollection(
  userId: string,
  input: { name_ar: string; description?: string; is_public?: boolean },
): Promise<CollectionRow> {
  const res = await query<CollectionRow>(
    `INSERT INTO collections (user_id, name_ar, description, is_public)
     VALUES ($1, $2, $3, $4) RETURNING id, user_id, name_ar, description, is_public, created_at, updated_at`,
    [userId, input.name_ar, input.description ?? null, input.is_public ?? false],
  );
  const row = res.rows[0];
  if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء المجموعة');
  return { ...row, deals_count: 0 };
}

async function getCollectionOrThrow(collectionId: string): Promise<CollectionRow> {
  const res = await query<CollectionRow>(`${COLLECTION_SELECT} WHERE c.id = $1`, [collectionId]);
  const row = res.rows[0];
  if (!row) throw notFound('المجموعة');
  return row;
}

/** المجموعة العامة يراها الجميع؛ الخاصة لا يراها إلا مالكها. */
export async function getCollection(collectionId: string, userId?: string): Promise<CollectionRow> {
  const row = await getCollectionOrThrow(collectionId);
  if (!row.is_public && row.user_id !== userId) throw forbidden('هذه المجموعة خاصة');
  return row;
}

export async function updateCollection(
  userId: string,
  collectionId: string,
  patch: { name_ar?: string; description?: string; is_public?: boolean },
): Promise<CollectionRow> {
  const row = await getCollectionOrThrow(collectionId);
  if (row.user_id !== userId) throw forbidden('هذه المجموعة ليست لك');
  const fields: string[] = [];
  const params: unknown[] = [];
  const push = (sql: string, value: unknown): void => { params.push(value); fields.push(`${sql} = $${params.length}`); };
  if (patch.name_ar !== undefined) push('name_ar', patch.name_ar);
  if (patch.description !== undefined) push('description', patch.description);
  if (patch.is_public !== undefined) push('is_public', patch.is_public);
  if (fields.length === 0) return row;
  params.push(collectionId);
  const res = await query<CollectionRow>(
    `UPDATE collections SET ${fields.join(', ')} WHERE id = $${params.length}
     RETURNING id, user_id, name_ar, description, is_public, created_at, updated_at`,
    params,
  );
  const updated = res.rows[0];
  if (!updated) throw notFound('المجموعة');
  return { ...updated, deals_count: row.deals_count };
}

export async function deleteCollection(userId: string, collectionId: string): Promise<void> {
  const row = await getCollectionOrThrow(collectionId);
  if (row.user_id !== userId) throw forbidden('هذه المجموعة ليست لك');
  await query(`DELETE FROM collections WHERE id = $1`, [collectionId]);
}

export async function addDealToCollection(userId: string, collectionId: string, dealId: string): Promise<{ added: boolean }> {
  const row = await getCollectionOrThrow(collectionId);
  if (row.user_id !== userId) throw forbidden('هذه المجموعة ليست لك');
  const deal = await query(`SELECT 1 FROM deals WHERE id = $1`, [dealId]);
  if (deal.rowCount === 0) throw notFound('العرض');
  const res = await query(
    `INSERT INTO collection_deals (collection_id, deal_id) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
    [collectionId, dealId],
  );
  return { added: (res.rowCount ?? 0) === 1 };
}

export async function removeDealFromCollection(userId: string, collectionId: string, dealId: string): Promise<void> {
  const row = await getCollectionOrThrow(collectionId);
  if (row.user_id !== userId) throw forbidden('هذه المجموعة ليست لك');
  const res = await query(
    `DELETE FROM collection_deals WHERE collection_id = $1 AND deal_id = $2`, [collectionId, dealId],
  );
  if (res.rowCount === 0) throw notFound('العرض في هذه المجموعة');
}

export async function listCollectionDeals(
  collectionId: string,
  userId: string | undefined,
  page: number,
  limit: number,
): Promise<{ items: unknown[]; total: number }> {
  const row = await getCollection(collectionId, userId);
  void row;
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM collection_deals WHERE collection_id = $1`, [collectionId],
  );
  const items = await query(
    `SELECT d.id, d.store_id, s.name_ar AS store_name_ar, s.logo_url AS store_logo_url,
       (s.verification_status = 'verified') AS store_verified, s.credibility_score,
       d.category_id, d.title_ar, d.description_ar, d.images, d.deal_type,
       d.original_price, d.discounted_price, d.discount_percentage, d.promo_code, d.tags,
       d.status, d.is_featured, d.expires_at, d.views_count, d.valid_votes_count, d.expired_votes_count,
       NULL::double precision AS distance_meters, NULL::text AS district_name_ar, NULL::text AS street_name_ar
     FROM collection_deals cd
     JOIN deals d ON d.id = cd.deal_id JOIN stores s ON s.id = d.store_id
     WHERE cd.collection_id = $1 ORDER BY cd.created_at DESC LIMIT $2 OFFSET $3`,
    [collectionId, limit, (page - 1) * limit],
  );
  return { items: items.rows, total: Number(total.rows[0]?.total ?? 0) };
}
