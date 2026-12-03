import { Worker } from 'bullmq';
import { Redis } from 'ioredis';
import { env } from '../config/env.js';
import { logger } from '../config/logger.js';
import { PRICE_DROP_QUEUE } from './queues.js';
import { runPriceSnapshotPass } from '../services/priceService.js';

/**
 * عامل لقطات الأسعار — كل 6 ساعات (مهمة متكررة تُجدول في queues.ts).
 * يلتقط سعر كل عرض نشط، يسجّل التغيير في price_history، ويفحص تنبيهات
 * انخفاض السعر ويرسل الـ push للمطابق منها. كل تمريرة idempotent:
 * إعادة التشغيل لا تكرر صفوف السجل ولا إشعارات أُرسلت خلال 24 ساعة.
 */
export function startPriceDropWorker(): Worker {
  const connection = new Redis(env.REDIS_URL, { maxRetriesPerRequest: null });
  const worker = new Worker(PRICE_DROP_QUEUE, async () => runPriceSnapshotPass(), { connection, concurrency: 1 });
  worker.on('failed', (_job, err) => logger.error('price snapshot job failed', { error: err.message }));
  return worker;
}
