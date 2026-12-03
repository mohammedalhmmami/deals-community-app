import { query, withTx } from '../config/db.js';

/**
 * النقاط والمكافآت — القاعدة الملزمة: لا نقاط على تصويت مكرر أو سبام.
 *
 * التنفيذ على مستوى قاعدة البيانات (وليس فحصاً في الذاكرة):
 * - كل فعل له dedupe_key ثابت: 'vote:<deal_id>'، 'save:<deal_id>'،
 *   'share:<deal_id>'، 'review:<store_id>'، 'price_drop:<deal_id>'.
 * - `UNIQUE (user_id, dedupe_key)` في points_ledger + `ON CONFLICT DO NOTHING`
 *   يجعل المنح ذرياً: إعادة الإرسال أو السبام المتزامن لا يمنح مرتين أبداً.
 * - رصيد users.points_balance يزيد فقط عندما يُدرج صف جديد فعلياً
 *   (rowCount = 1) — داخل المعاملة نفسها.
 */
export const POINTS = {
  vote_valid: 5, // تصويت صحيح أول على عرض
  save: 2, // حفظ عرض أول مرة
  share: 3, // مشاركة عرض أول مرة
  review: 10, // تقييم متجر أول مرة
  price_drop: 2, // تنبيه انخفاض سعر تحقق فعلاً
} as const;

export type PointsAction = keyof typeof POINTS;

export async function awardPoints(
  userId: string,
  action: PointsAction,
  dedupeKey: string,
  refs: { dealId?: string; storeId?: string } = {},
): Promise<{ awarded: boolean; points: number; balance: number }> {
  const points = POINTS[action];
  const awarded = await withTx(async (client) => {
    const ins = await client.query(
      `INSERT INTO points_ledger (user_id, deal_id, store_id, action_type, points, dedupe_key)
       VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT (user_id, dedupe_key) DO NOTHING`,
      [userId, refs.dealId ?? null, refs.storeId ?? null, action, points, dedupeKey],
    );
    if ((ins.rowCount ?? 0) === 0) return false; // مكرر / سبام — بلا نقاط
    await client.query(`UPDATE users SET points_balance = points_balance + $2 WHERE id = $1`, [userId, points]);
    return true;
  });
  const balanceRow = await query<{ points_balance: number }>(
    `SELECT points_balance FROM users WHERE id = $1`, [userId],
  );
  return { awarded, points: awarded ? points : 0, balance: Number(balanceRow.rows[0]?.points_balance ?? 0) };
}

export interface PointsLedgerRow {
  id: string;
  action_type: string;
  points: number;
  deal_id: string | null;
  store_id: string | null;
  created_at: string;
}

export async function getPoints(
  userId: string,
  page: number,
  limit: number,
): Promise<{ balance: number; total: number; items: PointsLedgerRow[] }> {
  const balanceRow = await query<{ points_balance: number }>(
    `SELECT points_balance FROM users WHERE id = $1`, [userId],
  );
  const total = await query<{ total: string }>(
    `SELECT COUNT(*)::text AS total FROM points_ledger WHERE user_id = $1`, [userId],
  );
  const rows = await query<PointsLedgerRow>(
    `SELECT id, action_type, points, deal_id, store_id, created_at
     FROM points_ledger WHERE user_id = $1 ORDER BY created_at DESC LIMIT $2 OFFSET $3`,
    [userId, limit, (page - 1) * limit],
  );
  return {
    balance: Number(balanceRow.rows[0]?.points_balance ?? 0),
    total: Number(total.rows[0]?.total ?? 0),
    items: rows.rows,
  };
}
