import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as dealsService from '../services/dealsService.js';
import { optionalAuth, requireAuth, requireUser } from '../middleware/auth.js';
import { writeRateLimit } from '../middleware/rateLimit.js';
import { ok, pageMeta, PaginationSchema } from '../utils/pagination.js';
import { checkIdempotency } from '../utils/idempotency.js';
import {
  DealsQuerySchema, NearbyQuerySchema, TrackSchema, VoteSchema,
  CommentSchema, SaveSchema, UuidSchema,
} from '../utils/validation.js';

const IdParam = z.object({ id: UuidSchema });

export async function dealsRoutes(app: FastifyInstance): Promise<void> {
  app.get('/deals', { preHandler: optionalAuth }, async (req, reply) => {
    const q = DealsQuerySchema.parse(req.query);
    const { items, total } = await dealsService.listDeals(q, req.user?.id);
    return reply.send(ok(items, pageMeta(total, q.page, q.limit)));
  });

  app.get('/deals/nearby', { preHandler: optionalAuth }, async (req, reply) => {
    const q = NearbyQuerySchema.parse(req.query);
    const { items, total } = await dealsService.listNearbyDeals(q, req.user?.id);
    return reply.send(ok(items, pageMeta(total, q.page, q.limit)));
  });

  app.get('/deals/saved', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { page, limit } = PaginationSchema.parse(req.query);
    const { items, total } = await dealsService.listSavedDeals(user.id, page, limit);
    return reply.send(ok(items, pageMeta(total, page, limit)));
  });

  app.get('/deals/:id', { preHandler: optionalAuth }, async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const q = z.object({ lat: z.coerce.number().optional(), lng: z.coerce.number().optional() }).parse(req.query);
    const deal = await dealsService.getDealById(id, req.user?.id, q.lat, q.lng);
    return reply.send(ok(deal));
  });

  app.post('/deals/:id/track', { preHandler: optionalAuth }, async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const body = TrackSchema.parse(req.body);
    const key = req.headers['idempotency-key'];
    const first = await checkIdempotency(typeof key === 'string' ? key : undefined, `track:${req.user?.id ?? req.ip}:${id}:${body.type}`);
    if (!first) return reply.send(ok({ replayed: true }));
    const counts = await dealsService.trackDeal(id, body.type, req.user?.id);
    return reply.send(ok(counts));
  });

  app.post('/deals/:id/vote', { preHandler: [requireAuth, writeRateLimit] }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = VoteSchema.parse(req.body);
    const key = req.headers['idempotency-key'];
    const first = await checkIdempotency(typeof key === 'string' ? key : undefined, `vote:${user.id}:${id}`);
    if (!first) {
      const deal = await dealsService.getDealById(id, user.id);
      return reply.send(ok({ valid_votes_count: deal.valid_votes_count, expired_votes_count: deal.expired_votes_count, status: deal.status, my_vote: deal.my_vote, replayed: true }));
    }
    const result = await dealsService.voteDeal(id, user.id, body.vote_type);
    return reply.send(ok(result));
  });

  app.get('/deals/:id/comments', async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const { page, limit } = PaginationSchema.parse(req.query);
    const { items, total } = await dealsService.listComments(id, page, limit);
    return reply.send(ok(items, pageMeta(total, page, limit)));
  });

  app.post('/deals/:id/comments', { preHandler: [requireAuth, writeRateLimit] }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = CommentSchema.parse(req.body);
    const comment = await dealsService.addComment(id, user.id, body.content);
    return reply.status(201).send(ok(comment));
  });

  app.post('/deals/:id/save', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = SaveSchema.parse(req.body ?? {});
    const result = await dealsService.saveDeal(id, user.id, body.saved);
    return reply.send(ok(result));
  });
}
