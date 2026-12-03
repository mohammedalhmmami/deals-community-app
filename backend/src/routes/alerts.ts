import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as alertsService from '../services/alertsService.js';
import { requireAuth, requireUser } from '../middleware/auth.js';
import { ok } from '../utils/pagination.js';
import { CreateAlertSchema, NotificationSettingsSchema, UuidSchema } from '../utils/validation.js';

export async function alertsRoutes(app: FastifyInstance): Promise<void> {
  app.get('/alerts', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    return reply.send(ok(await alertsService.listAlerts(user.id)));
  });

  app.post('/alerts', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = CreateAlertSchema.parse(req.body);
    const alert = await alertsService.createAlert(user.id, body);
    return reply.status(201).send(ok(alert));
  });

  app.delete('/alerts/:id', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    await alertsService.deleteAlert(user.id, id);
    return reply.send(ok({ deleted: true }));
  });

  app.get('/users/notification-settings', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    return reply.send(ok(await alertsService.getNotificationSettings(user.id)));
  });

  app.patch('/users/notification-settings', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = NotificationSettingsSchema.parse(req.body);
    return reply.send(ok(await alertsService.updateNotificationSettings(user.id, body)));
  });
}
