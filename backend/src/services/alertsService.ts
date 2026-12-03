import { query } from '../config/db.js';
import { notFound, ApiError } from '../utils/errors.js';

export interface AlertRow {
  id: string; user_id: string; alert_type: string; keyword: string | null;
  target_id: string | null; min_discount_percentage: number | null;
  city_id: string | null; is_active: boolean; created_at: string;
}

export async function listAlerts(userId: string): Promise<AlertRow[]> {
  const res = await query<AlertRow>(
    `SELECT * FROM smart_alerts WHERE user_id = $1 ORDER BY created_at DESC`, [userId],
  );
  return res.rows;
}

export async function createAlert(userId: string, input: {
  alert_type: 'keyword' | 'store' | 'category';
  keyword?: string; target_id?: string; min_discount_percentage?: number; city_id?: string;
}): Promise<AlertRow> {
  if (input.alert_type !== 'keyword' && input.target_id) {
    const table = input.alert_type === 'store' ? 'stores' : 'categories';
    const exists = await query(`SELECT 1 FROM ${table} WHERE id = $1`, [input.target_id]);
    if (exists.rowCount === 0) throw notFound(input.alert_type === 'store' ? 'المتجر' : 'الفئة');
  }
  if (input.city_id) {
    const city = await query(`SELECT 1 FROM cities WHERE id = $1`, [input.city_id]);
    if (city.rowCount === 0) throw notFound('المدينة');
  }
  const existing = await query(
    `SELECT id FROM smart_alerts WHERE user_id = $1 AND alert_type = $2
       AND COALESCE(keyword,'') = COALESCE($3,'') AND COALESCE(target_id::text,'') = COALESCE($4,'') AND is_active = true`,
    [userId, input.alert_type, input.keyword ?? null, input.target_id ?? null],
  );
  if (existing.rowCount && existing.rowCount > 0) throw new ApiError('ALREADY_EXISTS', 'يوجد تنبيه مشابه مفعّل بالفعل');
  const res = await query<AlertRow>(
    `INSERT INTO smart_alerts (user_id, alert_type, keyword, target_id, min_discount_percentage, city_id)
     VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
    [userId, input.alert_type, input.keyword ?? null, input.target_id ?? null, input.min_discount_percentage ?? null, input.city_id ?? null],
  );
  const row = res.rows[0];
  if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء التنبيه');
  return row;
}

export async function deleteAlert(userId: string, alertId: string): Promise<void> {
  const res = await query(`DELETE FROM smart_alerts WHERE id = $1 AND user_id = $2`, [alertId, userId]);
  if (res.rowCount === 0) throw notFound('التنبيه');
}

export interface NotificationSettings {
  geo_alerts_enabled: boolean;
  geo_radius_meters: number;
  max_daily_geo_pushes: number;
  quiet_hours_start: string;
  quiet_hours_end: string;
  enabled_category_ids: unknown;
  fcm_tokens: unknown;
  last_geo_push_at: string | null;
  daily_geo_push_count: number;
}

export async function getNotificationSettings(userId: string): Promise<NotificationSettings> {
  const res = await query<NotificationSettings>(
    `SELECT geo_alerts_enabled, geo_radius_meters, max_daily_geo_pushes, quiet_hours_start,
            quiet_hours_end, enabled_category_ids, fcm_tokens, last_geo_push_at, daily_geo_push_count
     FROM user_notification_settings WHERE user_id = $1`,
    [userId],
  );
  const row = res.rows[0];
  if (!row) throw notFound('إعدادات الإشعارات');
  return row;
}

export async function updateNotificationSettings(
  userId: string,
  patch: Partial<NotificationSettings>,
): Promise<NotificationSettings> {
  const fields: string[] = [];
  const params: unknown[] = [];
  const push = (sql: string, value: unknown): void => { params.push(value); fields.push(`${sql} = $${params.length}`); };
  if (patch.geo_alerts_enabled !== undefined) push('geo_alerts_enabled', patch.geo_alerts_enabled);
  if (patch.geo_radius_meters !== undefined) push('geo_radius_meters', patch.geo_radius_meters);
  if (patch.max_daily_geo_pushes !== undefined) push('max_daily_geo_pushes', patch.max_daily_geo_pushes);
  if (patch.quiet_hours_start !== undefined) push('quiet_hours_start', patch.quiet_hours_start);
  if (patch.quiet_hours_end !== undefined) push('quiet_hours_end', patch.quiet_hours_end);
  if (patch.enabled_category_ids !== undefined) push('enabled_category_ids', JSON.stringify(patch.enabled_category_ids));
  if (patch.fcm_tokens !== undefined) push('fcm_tokens', JSON.stringify(patch.fcm_tokens));
  if (fields.length === 0) return getNotificationSettings(userId);
  params.push(userId);
  const res = await query<NotificationSettings>(
    `UPDATE user_notification_settings SET ${fields.join(', ')} WHERE user_id = $${params.length}
     RETURNING geo_alerts_enabled, geo_radius_meters, max_daily_geo_pushes, quiet_hours_start,
       quiet_hours_end, enabled_category_ids, fcm_tokens, last_geo_push_at, daily_geo_push_count`,
    params,
  );
  const row = res.rows[0];
  if (!row) throw notFound('إعدادات الإشعارات');
  return row;
}
