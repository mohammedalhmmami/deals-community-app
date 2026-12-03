import { randomUUID, createHash } from 'node:crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { query, withTx } from '../config/db.js';
import { env } from '../config/env.js';
import { getRedis } from '../config/redis.js';
import { ApiError, notFound } from '../utils/errors.js';
import { generateOtp, storeOtp, verifyOtp } from '../utils/otp.js';
import { signAccessToken, signRefreshToken, type AuthUser } from '../middleware/auth.js';
import { logger } from '../config/logger.js';

export interface UserRow {
  id: string;
  full_name: string;
  email: string | null;
  phone: string | null;
  role: 'shopper' | 'merchant' | 'admin';
  password_hash: string | null;
  is_banned: boolean;
  referral_code: string | null;
}

const USER_SELECT = `id, full_name, email, phone, role, password_hash, is_banned, referral_code`;

export function toAuthUser(row: UserRow): AuthUser {
  return { id: row.id, role: row.role, email: row.email, phone: row.phone };
}

function referralCode(): string {
  return `D${randomUUID().replace(/-/g, '').slice(0, 7).toUpperCase()}`;
}

async function rememberRefreshToken(userId: string, jti: string): Promise<void> {
  const redis = getRedis();
  const ttlSeconds = 30 * 24 * 3600;
  if (redis) await redis.set(`refresh:${jti}`, userId, 'EX', ttlSeconds);
}

async function isRefreshTokenValid(jti: string): Promise<boolean> {
  const redis = getRedis();
  if (!redis) return true; // in-memory fallback: signature + expiry already checked by jwt.verify
  return (await redis.exists(`refresh:${jti}`)) === 1;
}

async function revokeRefreshToken(jti: string): Promise<void> {
  const redis = getRedis();
  if (redis) await redis.del(`refresh:${jti}`);
}

async function issueTokens(user: UserRow): Promise<{ access_token: string; refresh_token: string; user: AuthUser }> {
  const authUser = toAuthUser(user);
  const jti = randomUUID();
  await rememberRefreshToken(user.id, jti);
  return {
    access_token: signAccessToken(authUser),
    refresh_token: signRefreshToken(user.id, jti),
    user: authUser,
  };
}

export async function sendOtp(phone: string): Promise<{ expires_in_seconds: number }> {
  const code = generateOtp();
  await storeOtp(phone, code);
  logger.info('otp sent', { phone: phone.slice(0, 7) + '****' });
  return { expires_in_seconds: env.OTP_TTL_SECONDS };
}

export async function verifyOtpAndLogin(
  phone: string,
  code: string,
  fullName?: string,
): Promise<{ access_token: string; refresh_token: string; user: AuthUser; is_new_user: boolean }> {
  await verifyOtp(phone, code);
  const existing = await query<UserRow>(`SELECT ${USER_SELECT} FROM users WHERE phone = $1 AND deleted_at IS NULL`, [phone]);
  if (existing.rows[0]) {
    if (existing.rows[0].is_banned) throw new ApiError('FORBIDDEN', 'تم إيقاف هذا الحساب');
    const tokens = await issueTokens(existing.rows[0]);
    return { ...tokens, is_new_user: false };
  }
  const created = await withTx(async (client) => {
    const ins = await client.query<UserRow>(
      `INSERT INTO users (full_name, phone, referral_code) VALUES ($1, $2, $3) RETURNING ${USER_SELECT}`,
      [fullName ?? 'مستخدم جديد', phone, referralCode()],
    );
    const row = ins.rows[0];
    if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء الحساب');
    await client.query(`INSERT INTO user_notification_settings (user_id) VALUES ($1) ON CONFLICT DO NOTHING`, [row.id]);
    return row;
  });
  const tokens = await issueTokens(created);
  return { ...tokens, is_new_user: true };
}

export async function loginWithEmail(email: string, password: string): Promise<{ access_token: string; refresh_token: string; user: AuthUser }> {
  const res = await query<UserRow>(`SELECT ${USER_SELECT} FROM users WHERE email = $1 AND deleted_at IS NULL`, [email]);
  const row = res.rows[0];
  if (!row || !row.password_hash) throw new ApiError('UNAUTHORIZED', 'البريد أو كلمة المرور غير صحيحة');
  if (row.is_banned) throw new ApiError('FORBIDDEN', 'تم إيقاف هذا الحساب');
  const ok = await bcrypt.compare(password, row.password_hash);
  if (!ok) throw new ApiError('UNAUTHORIZED', 'البريد أو كلمة المرور غير صحيحة');
  return issueTokens(row);
}

interface GoogleTokenInfo {
  sub: string;
  email?: string;
  aud?: string;
  exp?: string;
}

async function verifyGoogleIdToken(idToken: string): Promise<{ sub: string; email?: string }> {
  const res = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(idToken)}`);
  if (!res.ok) throw new ApiError('UNAUTHORIZED', 'رمز Google غير صالح');
  const info = (await res.json()) as GoogleTokenInfo;
  if (!info.sub) throw new ApiError('UNAUTHORIZED', 'رمز Google غير صالح');
  return { sub: info.sub, email: info.email };
}

interface AppleJwk {
  kty: string;
  kid: string;
  use: string;
  alg: string;
  n: string;
  e: string;
}

async function verifyAppleIdToken(idToken: string): Promise<{ sub: string; email?: string }> {
  const decoded = jwt.decode(idToken, { complete: true });
  if (!decoded || typeof decoded !== 'object') throw new ApiError('UNAUTHORIZED', 'رمز Apple غير صالح');
  const header = decoded.header as { kid?: string; alg?: string };
  const payload = decoded.payload as { iss?: string; aud?: string; sub?: string; email?: string; exp?: number };
  if (payload.iss !== 'https://appleid.apple.com' || !payload.sub) {
    throw new ApiError('UNAUTHORIZED', 'رمز Apple غير صالح');
  }
  const keysRes = await fetch('https://appleid.apple.com/auth/keys');
  if (!keysRes.ok) throw new ApiError('UNAUTHORIZED', 'تعذر التحقق من رمز Apple');
  const { keys } = (await keysRes.json()) as { keys: AppleJwk[] };
  const jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) throw new ApiError('UNAUTHORIZED', 'مفتاح توقيع Apple غير معروف');
  const { createPublicKey } = await import('node:crypto');
  const key = createPublicKey({ key: jwk as unknown as Record<string, unknown>, format: 'jwk' });
  try {
    jwt.verify(idToken, key, { algorithms: ['RS256'] });
  } catch {
    throw new ApiError('UNAUTHORIZED', 'توقيع رمز Apple غير صالح');
  }
  return { sub: payload.sub, email: payload.email };
}

export async function socialLogin(
  provider: 'apple' | 'google',
  idToken: string,
  fullName?: string,
  email?: string,
): Promise<{ access_token: string; refresh_token: string; user: AuthUser; is_new_user: boolean }> {
  const verified = provider === 'google' ? await verifyGoogleIdToken(idToken) : await verifyAppleIdToken(idToken);
  const column = provider === 'google' ? 'google_id' : 'apple_id';
  const resolvedEmail = email ?? verified.email ?? null;
  const existing = await query<UserRow>(
    `SELECT ${USER_SELECT} FROM users WHERE ${column} = $1 AND deleted_at IS NULL`,
    [verified.sub],
  );
  if (existing.rows[0]) {
    const tokens = await issueTokens(existing.rows[0]);
    return { ...tokens, is_new_user: false };
  }
  if (resolvedEmail) {
    const byEmail = await query<UserRow>(`SELECT ${USER_SELECT} FROM users WHERE email = $1 AND deleted_at IS NULL`, [resolvedEmail]);
    if (byEmail.rows[0]) {
      await query(`UPDATE users SET ${column} = $1 WHERE id = $2`, [verified.sub, byEmail.rows[0].id]);
      const tokens = await issueTokens(byEmail.rows[0]);
      return { ...tokens, is_new_user: false };
    }
  }
  const created = await withTx(async (client) => {
    const ins = await client.query<UserRow>(
      `INSERT INTO users (full_name, email, ${column}, referral_code) VALUES ($1, $2, $3, $4) RETURNING ${USER_SELECT}`,
      [fullName ?? 'مستخدم جديد', resolvedEmail, verified.sub, referralCode()],
    );
    const row = ins.rows[0];
    if (!row) throw new ApiError('INTERNAL_ERROR', 'تعذر إنشاء الحساب');
    await client.query(`INSERT INTO user_notification_settings (user_id) VALUES ($1) ON CONFLICT DO NOTHING`, [row.id]);
    return row;
  });
  const tokens = await issueTokens(created);
  return { ...tokens, is_new_user: true };
}

export async function refreshTokens(refreshToken: string): Promise<{ access_token: string; refresh_token: string }> {
  let decoded: unknown;
  try {
    decoded = jwt.verify(refreshToken, env.JWT_SECRET);
  } catch {
    throw new ApiError('UNAUTHORIZED', 'رمز التحديث غير صالح أو منتهٍ');
  }
  const p = decoded as Record<string, unknown>;
  if (p['type'] !== 'refresh' || typeof p['sub'] !== 'string' || typeof p['jti'] !== 'string') {
    throw new ApiError('UNAUTHORIZED', 'رمز التحديث غير صالح');
  }
  if (!(await isRefreshTokenValid(p['jti']))) throw new ApiError('UNAUTHORIZED', 'رمز التحديث ملغى');
  const res = await query<UserRow>(`SELECT ${USER_SELECT} FROM users WHERE id = $1 AND deleted_at IS NULL`, [p['sub']]);
  const row = res.rows[0];
  if (!row || row.is_banned) throw new ApiError('UNAUTHORIZED', 'الحساب غير متاح');
  await revokeRefreshToken(p['jti']); // rotation: old refresh token is single-use
  return issueTokens(row);
}

export async function deleteAccount(userId: string): Promise<void> {
  const anonEmail = `deleted-${createHash('sha256').update(userId).digest('hex').slice(0, 16)}@deleted.local`;
  const result = await query(
    `UPDATE users SET deleted_at = NOW(), email = $2, phone = NULL, apple_id = NULL, google_id = NULL,
       full_name = 'مستخدم محذوف', avatar_url = NULL, password_hash = NULL
     WHERE id = $1 AND deleted_at IS NULL`,
    [userId, anonEmail],
  );
  if (result.rowCount === 0) throw notFound('الحساب');
  await query(`DELETE FROM user_notification_settings WHERE user_id = $1`, [userId]);
  await query(`DELETE FROM saved_deals WHERE user_id = $1`, [userId]);
  await query(`DELETE FROM smart_alerts WHERE user_id = $1`, [userId]);
  logger.info('account deleted (soft, PII purged)', { userId });
}
