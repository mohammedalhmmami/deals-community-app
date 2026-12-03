import { buildApp } from './app.js';
import { env } from './config/env.js';
import { logger } from './config/logger.js';
import { scheduleRecurringJobs } from './workers/queues.js';
import { startGeoPushWorker } from './workers/geoPushWorker.js';
import { startExpiryWorker } from './workers/expiryWorker.js';
import { startPriceDropWorker } from './workers/priceDropWorker.js';
import { pool } from './config/db.js';

async function startWorkers(): Promise<void> {
  if (process.env.RUN_WORKERS === 'false') {
    logger.info('workers disabled (RUN_WORKERS=false)');
    return;
  }
  try {
    startGeoPushWorker();
    startExpiryWorker();
    startPriceDropWorker();
    await scheduleRecurringJobs();
    logger.info('workers started (geo-push + expiry every 60s + price snapshot every 6h)');
  } catch (err) {
    // API must stay up even if Redis is down; workers retry via BullMQ once Redis returns.
    logger.warn('workers could not start (Redis down?) — API continues without background jobs', {
      error: err instanceof Error ? err.message : String(err),
    });
  }
}

async function main(): Promise<void> {
  const app = buildApp();
  await startWorkers();
  await app.listen({ port: env.PORT, host: env.HOST });
  logger.info('deals-community backend listening', { port: env.PORT, env: env.NODE_ENV });

  const shutdown = async (signal: string): Promise<void> => {
    logger.info('shutting down', { signal });
    await app.close();
    await pool.end();
    process.exit(0);
  };
  process.on('SIGINT', () => void shutdown('SIGINT'));
  process.on('SIGTERM', () => void shutdown('SIGTERM'));
}

main().catch((err: unknown) => {
  logger.error('fatal startup error', { error: err instanceof Error ? err.message : String(err) });
  process.exit(1);
});
