import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as merchantsService from '../services/merchantsService.js';
import { getAdvancedDashboard } from '../services/merchantAnalyticsService.js';
import { requireAuth, requireUser, requireRole } from '../middleware/auth.js';
import { writeRateLimit } from '../middleware/rateLimit.js';
import { ok } from '../utils/pagination.js';
import {
  RegisterStoreSchema, CreateBranchSchema, CreateDealSchema, UpdateDealSchema,
  PromoteDealSchema, UuidSchema,
} from '../utils/validation.js';

const merchantGuard = [requireAuth, requireRole('merchant', 'admin')];

export async function merchantsRoutes(app: FastifyInstance): Promise<void> {
  app.post('/merchants/register', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = RegisterStoreSchema.parse(req.body);
    const store = await merchantsService.registerStore(user.id, body);
    return reply.status(201).send(ok(store));
  });

  app.get('/merchants/dashboard', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    return reply.send(ok(await merchantsService.getDashboard(user.id)));
  });

  app.get('/merchants/dashboard/advanced', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    const q = z.object({ store_id: UuidSchema.optional() }).parse(req.query);
    return reply.send(ok(await getAdvancedDashboard(user.id, q.store_id)));
  });

  app.post('/merchants/branches', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    const body = CreateBranchSchema.parse(req.body);
    const branch = await merchantsService.createBranch(user.id, body);
    return reply.status(201).send(ok(branch));
  });

  app.post('/merchants/deals', { preHandler: [...merchantGuard, writeRateLimit] }, async (req, reply) => {
    const user = requireUser(req);
    const body = CreateDealSchema.parse(req.body);
    const deal = await merchantsService.createDeal(user.id, body);
    return reply.status(201).send(ok(deal));
  });

  app.patch('/merchants/deals/:id', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const body = UpdateDealSchema.parse(req.body);
    const deal = await merchantsService.updateDeal(user.id, id, body);
    return reply.send(ok(deal));
  });

  app.post('/merchants/deals/:id/status', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const { status } = z.object({ status: z.enum(['paused', 'active', 'expired']) }).parse(req.body);
    const deal = await merchantsService.setDealStatus(user.id, id, status);
    return reply.send(ok(deal));
  });

  app.post('/merchants/deals/:id/promote', { preHandler: merchantGuard }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const body = PromoteDealSchema.parse(req.body);
    const promo = await merchantsService.promoteDeal(user.id, id, body);
    return reply.status(201).send(ok(promo));
  });

  app.get('/merchants/packages', { preHandler: merchantGuard }, async (_req, reply) => {
    return reply.send(ok(await merchantsService.listPackages()));
  });
}
