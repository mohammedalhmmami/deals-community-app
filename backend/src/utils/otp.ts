import { randomInt, createHash } from 'node:crypto';
import { env } from '../config/env.js';
import { getRedis } from '../config/redis.js';
import { logger } from '../config/logger.js';
import { ApiError } from './errors.js';

interface OtpRecord {
  codeHash: string;
  expiresAt: number;
  attempts: number;
}

/** In-memory fallback when Redis is unavailable (single instance only). */
const memoryStore = new Map<string, OtpRecord>();

function hashCode(code: string, phone: string): string {
  return createHash('sha256').update(`${phone}:${code}:${env.JWT_SECRET}`).digest('hex');
}

export interface SmsProvider {
  send(phone: string, code: string): Promise<void>;
}

/**
 * Development provider: prints the code to structured logs.
 * Production providers (Twilio / Unifonic) plug in here behind SMS_PROVIDER;
 * the interface is the seam — no SMS is ever sent without a configured provider.
 */
export class ConsoleSmsProvider implements SmsProvider {
  async send(phone: string, code: string): Promise<void> {
    logger.info('[OTP:dev] verification code', { phone: phone.slice(0, 7) + '****', code });
  }
}

export const smsProvider: SmsProvider = new ConsoleSmsProvider();

export function generateOtp(): string {
  return String(randomInt(100_000, 1_000_000));
}

export async function storeOtp(phone: string, code: string): Promise<void> {
  const record: OtpRecord = {
    codeHash: hashCode(code, phone),
    expiresAt: Date.now() + env.OTP_TTL_SECONDS * 1000,
    attempts: 0,
  };
  const redis = getRedis();
  if (redis) {
    await redis.set(`otp:${phone}`, JSON.stringify(record), 'EX', env.OTP_TTL_SECONDS);
  } else {
    memoryStore.set(phone, record);
  }
  await smsProvider.send(phone, code);
}

export async function verifyOtp(phone: string, code: string): Promise<void> {
  const redis = getRedis();
  let record: OtpRecord | null = null;
  if (redis) {
    const raw = await redis.get(`otp:${phone}`);
    record = raw ? (JSON.parse(raw) as OtpRecord) : null;
  } else {
    record = memoryStore.get(phone) ?? null;
  }
  if (!record) throw new ApiError('OTP_EXPIRED', 'انتهت صلاحية رمز التحقق أو لم يُرسل، أعد الطلب');
  if (Date.now() > record.expiresAt) {
    await clearOtp(phone);
    throw new ApiError('OTP_EXPIRED', 'انتهت صلاحية رمز التحقق، أعد الطلب');
  }
  if (record.attempts >= env.OTP_MAX_ATTEMPTS) {
    throw new ApiError('OTP_TOO_MANY_ATTEMPTS', 'تجاوزت عدد المحاولات، أعد طلب رمز جديد');
  }
  if (record.codeHash !== hashCode(code, phone)) {
    record.attempts += 1;
    if (redis) await redis.set(`otp:${phone}`, JSON.stringify(record), 'KEEPTTL');
    else memoryStore.set(phone, record);
    throw new ApiError('OTP_INVALID', 'رمز التحقق غير صحيح');
  }
  await clearOtp(phone);
}

export async function clearOtp(phone: string): Promise<void> {
  const redis = getRedis();
  if (redis) await redis.del(`otp:${phone}`);
  else memoryStore.delete(phone);
}
