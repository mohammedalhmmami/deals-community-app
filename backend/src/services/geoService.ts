import { query } from '../config/db.js';
import { toGeographyPoint } from '../utils/geo.js';
import { getGeoPushQueue } from '../workers/queues.js';
import { logger } from '../config/logger.js';

export interface CityRow { id: string; name_ar: string; name_en: string; lat: number; lng: number; is_active: boolean }
export interface DistrictRow { id: string; city_id: string; name_ar: string; name_en: string; lat: number; lng: number }
export interface CategoryRow { id: string; name_ar: string; name_en: string; icon_name: string; color_hex: string; sort_order: number }

export async function listCities(): Promise<CityRow[]> {
  const res = await query<CityRow>(
    `SELECT id, name_ar, name_en, ST_Y(center_point::geometry) AS lat, ST_X(center_point::geometry) AS lng, is_active
     FROM cities WHERE is_active = true ORDER BY name_ar`,
  );
  return res.rows;
}

export async function listDistricts(cityId: string): Promise<DistrictRow[]> {
  const res = await query<DistrictRow>(
    `SELECT id, city_id, name_ar, name_en, ST_Y(center_point::geometry) AS lat, ST_X(center_point::geometry) AS lng
     FROM districts WHERE city_id = $1 AND is_active = true ORDER BY name_ar`,
    [cityId],
  );
  return res.rows;
}

export async function listCategories(): Promise<CategoryRow[]> {
  const res = await query<CategoryRow>(
    `SELECT id, name_ar, name_en, icon_name, color_hex, sort_order FROM categories WHERE is_active = true ORDER BY sort_order`,
  );
  return res.rows;
}

/**
 * Reverse geocode purely from our own taxonomy: nearest district, then city,
 * using PostGIS ST_Distance (GIST-indexed). No external provider needed,
 * so it works offline of third-party APIs and never leaks user location.
 */
export async function reverseGeocode(lat: number, lng: number): Promise<{
  city: { id: string; name_ar: string; name_en: string } | null;
  district: { id: string; name_ar: string; name_en: string; distance_meters: number } | null;
  formatted_address: string;
}> {
  const point = toGeographyPoint(lat, lng);
  const district = await query<{
    id: string; name_ar: string; name_en: string; distance_meters: number;
    city_id: string; city_name_ar: string; city_name_en: string;
  }>(
    `SELECT d.id, d.name_ar, d.name_en, ST_Distance(d.center_point, ST_GeogFromText($1)) AS distance_meters,
            c.id AS city_id, c.name_ar AS city_name_ar, c.name_en AS city_name_en
     FROM districts d JOIN cities c ON c.id = d.city_id
     ORDER BY d.center_point <-> ST_GeogFromText($1) LIMIT 1`,
    [point],
  );
  const row = district.rows[0];
  if (!row) {
    const city = await query<{ id: string; name_ar: string; name_en: string }>(
      `SELECT id, name_ar, name_en FROM cities ORDER BY center_point <-> ST_GeogFromText($1) LIMIT 1`,
      [point],
    );
    const c = city.rows[0];
    return { city: c ?? null, district: null, formatted_address: c ? c.name_ar : 'موقع غير معروف' };
  }
  return {
    city: { id: row.city_id, name_ar: row.city_name_ar, name_en: row.city_name_en },
    district: { id: row.id, name_ar: row.name_ar, name_en: row.name_en, distance_meters: Math.round(row.distance_meters) },
    formatted_address: `${row.name_ar}، ${row.city_name_ar}`,
  };
}

/**
 * Battery-friendly heartbeat: the client sends significant location changes
 * (not continuous tracking). The server only enqueues a geo-push check job;
 * all anti-spam rules live in the worker.
 */
export async function heartbeat(userId: string, lat: number, lng: number, accuracyMeters?: number): Promise<{ queued: boolean }> {
  const settings = await query<{ geo_alerts_enabled: boolean }>(
    `SELECT geo_alerts_enabled FROM user_notification_settings WHERE user_id = $1`,
    [userId],
  );
  if (!settings.rows[0]?.geo_alerts_enabled) return { queued: false };
  try {
    const queue = getGeoPushQueue();
    await queue.add('check-in', { userId, lat, lng, accuracyMeters: accuracyMeters ?? null }, { jobId: `hb:${userId}:${Math.floor(Date.now() / 300_000)}` });
    return { queued: true };
  } catch (err) {
    logger.warn('geo-push queue unavailable, heartbeat stored only', { error: err instanceof Error ? err.message : String(err) });
    return { queued: false };
  }
}
