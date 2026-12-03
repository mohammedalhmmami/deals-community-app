import { query, withTx } from '../config/db.js';
import { ApiError, notFound, forbidden } from '../utils/errors.js';
import { awardPoints } from './pointsService.js';

export interface StoreReviewRow {
  id: string;
  store_id: string;
  user_id: string;
  user_name: string | null;
  user_avatar: string | null;
  rating: number;
  content: string | null;
  photos: unknown;
  created_at: string;
  updated_at: string;
}

export async function getStoreReviews(
  storeId: string,
  page: number,
  limit: number,
): Promise<{ items: StoreReviewRow[]; total: number; average_rating: string | null; reviews_count: number }> {
  const store = await query(`SELECT 1 FROM stores WHERE id = $1`, [storeId]);
  if (store.rowCount === 0) throw notFound('المتجر');
  const summary = await query<{ average_rating: string | null; reviews_count: string }>(
    `SELECT ROUND(AVG(rating), 2)::text AS average_rating, COUNT(*)::text AS reviews_count
     FROM store_reviews WHERE store_id = $1`,
    [storeId],
  );
  const total = Number(summary.rows[0]?.reviews_count ?? 0);
  const rows = await query<StoreReviewRow>(
    `SELECT r.id, r.store_id, r.user_id, u.full_name AS user_name, u.avatar_url AS user_avatar,
            r.rating, r.content, r.photos, r.created_at, r.updated_at
     FROM store_reviews r JOIN users u ON u.id = r.user_id
     WHERE r.store_id = $1 ORDER BY r.created_at DESC LIMIT $2 OFFSET $3`,
    [storeId, limit, (page - 1) * limit],
  );
  return {
    items: rows.rows,
    total,
    average_rating: summary.rows[0]?.average_rating ?? null,
    reviews_count: total,
  };
}

/**
 * تقييم واحد لكل مستخدم+متجر — الإرسال الثاني يحدّث التقييم نفسه (upsert)
 * ولا يمنح نقاطاً جديدة. مصداقية المتجر تُعاد حساباً تلقائياً عبر trigger
 * قاعدة البيانات (متوسط التقييمات)، لا في كود التطبيق.
 */
export async function upsertReview(
  userId: string,
  storeId: string,
  input: { rating: number; content?: string; photos?: string[] },
): Promise<{ review: StoreReviewRow; points: { awarded: boolean; points: number; balance: number } }> {
  const store = await query<{ owner_user_id: string }>(`SELECT owner_user_id FROM stores WHERE id = $1`, [storeId]);
  if (!store.rows[0]) throw notFound('المتجر');
  if (store.rows[0].owner_user_id === userId) {
    throw new ApiError('INVALID_STATE', 'لا يمكنك تقييم متجرك');
  }
  const review = await withTx(async (client) => {
    const res = await client.query<StoreReviewRow>(
      `INSERT INTO store_reviews (store_id, user_id, rating, content, photos)
       VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (store_id, user_id) DO UPDATE
         SET rating = EXCLUDED.rating, content = EXCLUDED.content, photos = EXCLUDED.photos,
             updated_at = NOW()
       RETURNING id, store_id, user_id, rating, content, photos, created_at, updated_at`,
      [storeId, userId, input.rating, input.content ?? null, JSON.stringify(input.photos ?? [])],
    );
    const row = res.rows[0];
    if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر حفظ التقييم');
    return row;
  });
  // النقاط مرة واحدة فقط لأول تقييم لهذا المتجر (dedupe في points_ledger).
  const points = await awardPoints(userId, 'review', `review:${storeId}`, { storeId });
  const user = await query<{ full_name: string | null; avatar_url: string | null }>(
    `SELECT full_name, avatar_url FROM users WHERE id = $1`, [userId],
  );
  return {
    review: { ...review, user_name: user.rows[0]?.full_name ?? null, user_avatar: user.rows[0]?.avatar_url ?? null },
    points,
  };
}

export async function deleteReview(userId: string, storeId: string, reviewId: string): Promise<void> {
  const res = await query(
    `DELETE FROM store_reviews WHERE id = $1 AND store_id = $2 AND user_id = $3`,
    [reviewId, storeId, userId],
  );
  if (res.rowCount === 0) throw forbidden('هذا التقييم ليس لك أو غير موجود');
}
