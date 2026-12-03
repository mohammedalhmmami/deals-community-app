import { query } from '../config/db.js';
import { notFound, ApiError } from '../utils/errors.js';
import { createDeal, type CreateDealInput } from './merchantsService.js';

export async function getQueue(page: number, limit: number): Promise<unknown> {
  const offset = (page - 1) * limit;
  const pendingStores = await query(
    `SELECT s.id, s.name_ar, s.slug, s.category_id, s.created_at, u.full_name AS owner_name, u.phone AS owner_phone
     FROM stores s JOIN users u ON u.id = s.owner_user_id
     WHERE s.verification_status = 'pending' ORDER BY s.created_at ASC LIMIT $1 OFFSET $2`,
    [limit, offset],
  );
  const pendingDeals = await query(
    `SELECT d.id, d.title_ar, d.status, d.discount_percentage, d.created_at, s.name_ar AS store_name
     FROM deals d JOIN stores s ON s.id = d.store_id
     WHERE d.status = 'pending_review' ORDER BY d.created_at ASC LIMIT $1 OFFSET $2`,
    [limit, offset],
  );
  const openReports = await query(
    `SELECT r.id, r.target_type, r.target_id, r.reason, r.notes, r.created_at, u.full_name AS reporter_name
     FROM reports r JOIN users u ON u.id = r.reporter_user_id
     WHERE r.status = 'open' ORDER BY r.created_at ASC LIMIT $1 OFFSET $2`,
    [limit, offset],
  );
  const counts = await query<{ pending_stores: string; pending_deals: string; open_reports: string }>(
    `SELECT (SELECT COUNT(*) FROM stores WHERE verification_status='pending')::text AS pending_stores,
            (SELECT COUNT(*) FROM deals WHERE status='pending_review')::text AS pending_deals,
            (SELECT COUNT(*) FROM reports WHERE status='open')::text AS open_reports`,
  );
  return {
    pending_stores: pendingStores.rows,
    pending_deals: pendingDeals.rows,
    open_reports: openReports.rows,
    counts: counts.rows[0],
  };
}

export async function verifyStore(storeId: string, status: 'verified' | 'rejected', badges?: string[]): Promise<unknown> {
  const res = await query(
    `UPDATE stores SET verification_status = $1, badges = $2 WHERE id = $3
     RETURNING id, name_ar, verification_status, badges`,
    [status, JSON.stringify(badges ?? (status === 'verified' ? ['verified'] : [])), storeId],
  );
  const row = res.rows[0];
  if (!row) throw notFound('المتجر');
  return row;
}

export async function setDealStatusByAdmin(dealId: string, status: 'active' | 'rejected' | 'paused' | 'expired'): Promise<unknown> {
  const res = await query(
    `UPDATE deals SET status = $1 WHERE id = $2 RETURNING id, title_ar, status`,
    [status, dealId],
  );
  const row = res.rows[0];
  if (!row) throw notFound('العرض');
  return row;
}

export async function resolveReport(reportId: string, status: 'resolved' | 'dismissed'): Promise<unknown> {
  const res = await query(
    `UPDATE reports SET status = $1, resolved_at = NOW() WHERE id = $2 RETURNING id, target_type, target_id, status`,
    [status, reportId],
  );
  const row = res.rows[0];
  if (!row) throw notFound('البلاغ');
  return row;
}

/** Admin publishes a curated deal on behalf of a store (seed / demo content). */
export async function createCuratedDeal(adminId: string, input: CreateDealInput): Promise<unknown> {
  const store = await query<{ owner_user_id: string }>(`SELECT owner_user_id FROM stores WHERE id = $1`, [input.store_id]);
  if (!store.rows[0]) throw notFound('المتجر');
  // Curated deals go live immediately but are created by the admin user id.
  return createDeal(store.rows[0].owner_user_id, input, { status: 'active' }).catch((err: unknown) => {
    if (err instanceof ApiError) throw err;
    throw err;
  });
}

export async function createReport(userId: string, input: {
  target_type: 'deal' | 'comment' | 'store';
  target_id: string;
  reason: 'expired' | 'fake_discount' | 'spam' | 'inappropriate' | 'wrong_location';
  notes?: string;
}): Promise<unknown> {
  const table = input.target_type === 'deal' ? 'deals' : input.target_type === 'comment' ? 'deal_comments' : 'stores';
  const exists = await query(`SELECT 1 FROM ${table} WHERE id = $1`, [input.target_id]);
  if (exists.rowCount === 0) throw notFound('الهدف المُبلَّغ عنه');
  const res = await query(
    `INSERT INTO reports (reporter_user_id, target_type, target_id, reason, notes)
     VALUES ($1,$2,$3,$4,$5) RETURNING id, target_type, target_id, reason, status, created_at`,
    [userId, input.target_type, input.target_id, input.reason, input.notes ?? null],
  );
  return res.rows[0];
}

export async function blockUser(adminId: string, targetUserId: string): Promise<{ blocked: boolean }> {
  if (adminId === targetUserId) throw new ApiError('INVALID_STATE', 'لا يمكنك حظر نفسك');
  const res = await query(`UPDATE users SET is_banned = true WHERE id = $1 AND deleted_at IS NULL`, [targetUserId]);
  if (res.rowCount === 0) throw notFound('المستخدم');
  return { blocked: true };
}
