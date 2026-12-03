import { z } from 'zod';

/** Latitude / longitude validation — Saudi Arabia spans roughly 16–33N, 34–56E, but accept the full globe. */
export const LatSchema = z.number().min(-90).max(90);
export const LngSchema = z.number().min(-180).max(180);

export interface LatLng {
  lat: number;
  lng: number;
}

export function toGeographyPoint(lat: number, lng: number): string {
  return `SRID=4326;POINT(${lng} ${lat})`;
}

/** Haversine distance in metres — used only for display / fallback; DB queries use PostGIS. */
export function haversineMeters(a: LatLng, b: LatLng): number {
  const R = 6_371_000;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLng = ((b.lng - a.lng) * Math.PI) / 180;
  const la1 = (a.lat * Math.PI) / 180;
  const la2 = (b.lat * Math.PI) / 180;
  const h =
    Math.sin(dLat / 2) ** 2 + Math.cos(la1) * Math.cos(la2) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

export function formatDistance(meters: number | null | undefined): string {
  if (meters === null || meters === undefined || Number.isNaN(meters)) return '';
  if (meters < 1000) return `${Math.round(meters)}م`;
  return `${(meters / 1000).toFixed(1)}كم`;
}

/**
 * SQL fragment for the nearest-branch distance of a deal.
 * Uses the GIST index on store_branches.location via ST_DWithin + ST_Distance.
 * Bind order: $lat, $lng are appended by the caller as the last params.
 */
export const NEAREST_BRANCH_DISTANCE_SQL = `
  (SELECT ST_Distance(b.location, ST_GeogFromText($1))
   FROM store_branches b
   WHERE b.store_id = d.store_id AND b.is_active = true
   ORDER BY b.location <-> ST_GeogFromText($1) LIMIT 1)`;

export function isWithinQuietHours(
  now: Date,
  start: string,
  end: string,
  timeZone = 'Asia/Riyadh',
): boolean {
  const fmt = new Intl.DateTimeFormat('en-GB', {
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
    timeZone,
  });
  const current = fmt.format(now); // "HH:MM"
  if (start <= end) return current >= start && current < end;
  return current >= start || current < end; // overnight window, e.g. 23:00–08:00
}
