import 'dotenv/config';
import { z } from 'zod';

const EnvSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  HOST: z.string().default('0.0.0.0'),
  DATABASE_URL: z.string().min(1),
  REDIS_URL: z.string().default('redis://localhost:6379'),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET must be at least 32 characters'),
  JWT_ACCESS_EXPIRES_IN: z.string().default('15m'),
  JWT_REFRESH_EXPIRES_IN: z.string().default('30d'),
  OTP_TTL_SECONDS: z.coerce.number().int().positive().default(300),
  OTP_MAX_ATTEMPTS: z.coerce.number().int().positive().default(5),
  ENABLE_REVIEW_DEMO_DEALS: z
    .string()
    .default('false')
    .transform((v) => v === 'true'),
  SMS_PROVIDER: z.enum(['console', 'twilio', 'unifonic']).default('console'),
  FCM_SERVER_KEY: z.string().default(''),
  GEO_PUSH_MAX_DAILY: z.coerce.number().int().min(0).max(10).default(3),
  GEO_PUSH_MIN_INTERVAL_HOURS: z.coerce.number().int().positive().default(4),
  GEO_PUSH_DEDUPE_DAYS: z.coerce.number().int().positive().default(7),
  VOTE_AUTO_FLAG_THRESHOLD: z.coerce.number().int().positive().default(5),
});

export type Env = z.infer<typeof EnvSchema>;

function loadEnv(): Env {
  const parsed = EnvSchema.safeParse(process.env);
  if (!parsed.success) {
    const details = parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ');
    throw new Error(`Invalid environment configuration: ${details}`);
  }
  return parsed.data;
}

export const env: Env = loadEnv();
export const isProduction = env.NODE_ENV === 'production';
