import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as geoService from '../services/geoService.js';
import { requireAuth, requireUser } from '../middleware/auth.js';
import { ok } from '../utils/pagination.js';
import { ReverseGeocodeSchema, HeartbeatSchema, UuidSchema } from '../utils/validation.js';

export async function geoRoutes(app: FastifyInstance): Promise<void> {
  app.get('/cities', async (_req, reply) => {
    return reply.send(ok(await geoService.listCities()));
  });

  app.get('/cities/:id/districts', async (req, reply) => {
    const { id } = z.object({ id: UuidSchema }).parse(req.params);
    return reply.send(ok(await geoService.listDistricts(id)));
  });

  app.get('/categories', async (_req, reply) => {
    return reply.send(ok(await geoService.listCategories()));
  });

  app.post('/geo/reverse-geocode', async (req, reply) => {
    const body = ReverseGeocodeSchema.parse(req.body);
    return reply.send(ok(await geoService.reverseGeocode(body.lat, body.lng)));
  });

  app.post('/geo/heartbeat', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = HeartbeatSchema.parse(req.body);
    return reply.send(ok(await geoService.heartbeat(user.id, body.lat, body.lng, body.accuracy_meters)));
  });
}
