import Fastify, { type FastifyInstance } from 'fastify';
import cors from '@fastify/cors';
import { randomUUID } from 'node:crypto';
import { registerErrorHandler } from './middleware/errorHandler.js';
import { generalRateLimit } from './middleware/rateLimit.js';
import { authRoutes } from './routes/auth.js';
import { geoRoutes } from './routes/geo.js';
import { dealsRoutes } from './routes/deals.js';
import { advancedRoutes } from './routes/advanced.js';
import { alertsRoutes } from './routes/alerts.js';
import { merchantsRoutes } from './routes/merchants.js';
import { adminRoutes } from './routes/admin.js';
import { safetyRoutes } from './routes/safety.js';
import { checkDb } from './config/db.js';
import { checkRedis } from './config/redis.js';
import { ok } from './utils/pagination.js';

export function buildApp(): FastifyInstance {
  const app = Fastify({
    logger: false,
    trustProxy: true,
    genReqId: () => randomUUID(),
  });

  app.addHook('onRequest', async (req, reply) => {
    req.requestId = req.id;
    reply.header('X-Request-Id', req.id);
  });
  app.addHook('onRequest', generalRateLimit);

  void app.register(cors, { origin: true, credentials: true });
  registerErrorHandler(app);

  app.get('/health', async (_req, reply) => {
    const db = await checkDb();
    const redis = await checkRedis();
    const status = db ? 'ok' : 'degraded';
    return reply.status(db ? 200 : 503).send(ok({ status, db: db ? 'up' : 'down', redis: redis ? 'up' : 'down' }));
  });

  void app.register(async (api) => {
    await api.register(authRoutes);
    await api.register(geoRoutes);
    await api.register(dealsRoutes);
    await api.register(advancedRoutes);
    await api.register(alertsRoutes);
    await api.register(merchantsRoutes);
    await api.register(adminRoutes);
    await api.register(safetyRoutes);
  }, { prefix: '/api/v1' });

  return app;
}
