import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as adminService from '../services/adminService.js';
import { requireAuth, requireUser, requireRole } from '../middleware/auth.js';
import { ok } from '../utils/pagination.js';
import { CreateReportSchema, UuidSchema } from '../utils/validation.js';

export async function safetyRoutes(app: FastifyInstance): Promise<void> {
  app.post('/reports', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = CreateReportSchema.parse(req.body);
    const report = await adminService.createReport(user.id, body);
    return reply.status(201).send(ok(report));
  });

  app.post('/users/:id/block', { preHandler: [requireAuth, requireRole('admin')] }, async (req, reply) => {
    const admin = requireUser(req);
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    const result = await adminService.blockUser(admin.id, id);
    return reply.send(ok(result));
  });
}
