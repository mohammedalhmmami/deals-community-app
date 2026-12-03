import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as adminService from '../services/adminService.js';
import { requireAuth, requireRole } from '../middleware/auth.js';
import { ok, pageMeta, PaginationSchema } from '../utils/pagination.js';
import { VerifyStoreSchema, CuratedDealSchema, UuidSchema } from '../utils/validation.js';

const adminGuard = [requireAuth, requireRole('admin')];

export async function adminRoutes(app: FastifyInstance): Promise<void> {
  app.get('/admin/queue', { preHandler: adminGuard }, async (req, reply) => {
    const { page, limit } = PaginationSchema.parse(req.query);
    const queue = await adminService.getQueue(page, limit);
    return reply.send(ok(queue, pageMeta(0, page, limit)));
  });

  app.post('/admin/stores/:id/verify', { preHandler: adminGuard }, async (req, reply) => {
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const body = VerifyStoreSchema.parse(req.body);
    const store = await adminService.verifyStore(id, body.status, body.badges);
    return reply.send(ok(store));
  });

  app.post('/admin/deals/curated', { preHandler: adminGuard }, async (req, reply) => {
    const body = CuratedDealSchema.parse(req.body);
    const deal = await adminService.createCuratedDeal(req.user?.id ?? '', body);
    return reply.status(201).send(ok(deal));
  });

  app.patch('/admin/deals/:id/status', { preHandler: adminGuard }, async (req, reply) => {
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const { status } = z.object({ status: z.enum(['active', 'rejected', 'paused', 'expired']) }).parse(req.body);
    const deal = await adminService.setDealStatusByAdmin(id, status);
    return reply.send(ok(deal));
  });

  app.post('/admin/reports/:id/resolve', { preHandler: adminGuard }, async (req, reply) => {
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const { status } = z.object({ status: z.enum(['resolved', 'dismissed']) }).parse(req.body);
    const report = await adminService.resolveReport(id, status);
    return reply.send(ok(report));
  });
}
