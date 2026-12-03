import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { optionalAuth, requireAuth, requireUser } from '../middleware/auth.js';
import { writeRateLimit } from '../middleware/rateLimit.js';
import { ok, pageMeta, PaginationSchema } from '../utils/pagination.js';
import { getPriceHistory, createPriceDropAlert, listPriceDropAlerts, deletePriceDropAlert } from '../services/priceService.js';
import { getRecommended, getTrending, getDealByBarcode, compareDeals } from '../services/discoveryService.js';
import * as collectionsService from '../services/collectionsService.js';
import { getPoints, awardPoints } from '../services/pointsService.js';
import * as reviewsService from '../services/reviewsService.js';
import { notFound } from '../utils/errors.js';
import { query } from '../config/db.js';
import {
  PriceDropAlertSchema, CollectionSchema, UpdateCollectionSchema, AddToCollectionSchema,
  StoreReviewSchema, CompareQuerySchema, BarcodeQuerySchema, RecommendedQuerySchema, UuidSchema,
} from '../utils/validation.js';

const IdParam = z.object({ id: UuidSchema });

export async function advancedRoutes(app: FastifyInstance): Promise<void> {
  // ---------- الاكتشاف: توصيات + ترند + باركود + مقارنة ----------
  app.get('/deals/recommended', { preHandler: optionalAuth }, async (req, reply) => {
    const q = RecommendedQuerySchema.parse(req.query);
    const { items, total } = await getRecommended(req.user?.id, q);
    return reply.send(ok(items, pageMeta(total, q.page, q.limit)));
  });

  app.get('/deals/trending', async (req, reply) => {
    const { page, limit } = PaginationSchema.parse(req.query);
    const { items, total, window } = await getTrending(page, limit);
    return reply.send(ok({ window, deals: items }, pageMeta(total, page, limit)));
  });

  app.get('/deals/by-barcode', { preHandler: optionalAuth }, async (req, reply) => {
    const q = BarcodeQuerySchema.parse(req.query);
    const deal = await getDealByBarcode(q.code, req.user?.id);
    return reply.send(ok(deal));
  });

  app.get('/deals/compare', { preHandler: optionalAuth }, async (req, reply) => {
    const q = CompareQuerySchema.parse(req.query);
    const result = await compareDeals(q.ids, q.lat, q.lng);
    return reply.send(ok(result));
  });

  // ---------- سجل الأسعار ----------
  app.get('/deals/:id/price-history', async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const { page, limit } = PaginationSchema.parse(req.query);
    const { items, total, lowest_price, highest_price } = await getPriceHistory(id, page, limit);
    return reply.send(ok({ lowest_price, highest_price, history: items }, pageMeta(total, page, limit)));
  });

  // ---------- المشاركة (+3 نقاط لأول مشاركة لكل عرض) ----------
  app.post('/deals/:id/share', { preHandler: [requireAuth, writeRateLimit] }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const exists = await query(`SELECT 1 FROM deals WHERE id = $1`, [id]);
    if (exists.rowCount === 0) throw notFound('العرض');
    const points = await awardPoints(user.id, 'share', `share:${id}`, { dealId: id });
    return reply.send(ok({ shared: true, points_awarded: points.points, points_balance: points.balance }));
  });

  // ---------- تنبيهات انخفاض السعر ----------
  app.post('/alerts/price-drop', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = PriceDropAlertSchema.parse(req.body);
    const alert = await createPriceDropAlert(user.id, body);
    return reply.status(201).send(ok(alert));
  });

  app.get('/alerts/price-drop', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    return reply.send(ok(await listPriceDropAlerts(user.id)));
  });

  app.delete('/alerts/price-drop/:id', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    await deletePriceDropAlert(user.id, id);
    return reply.send(ok({ deleted: true }));
  });

  // ---------- المجموعات (قوائم المستخدم) ----------
  app.get('/collections', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    return reply.send(ok(await collectionsService.listCollections(user.id)));
  });

  app.post('/collections', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const body = CollectionSchema.parse(req.body);
    const collection = await collectionsService.createCollection(user.id, body);
    return reply.status(201).send(ok(collection));
  });

  app.get('/collections/:id', { preHandler: optionalAuth }, async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    return reply.send(ok(await collectionsService.getCollection(id, req.user?.id)));
  });

  app.patch('/collections/:id', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = UpdateCollectionSchema.parse(req.body);
    return reply.send(ok(await collectionsService.updateCollection(user.id, id, body)));
  });

  app.delete('/collections/:id', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    await collectionsService.deleteCollection(user.id, id);
    return reply.send(ok({ deleted: true }));
  });

  app.get('/collections/:id/deals', { preHandler: optionalAuth }, async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const { page, limit } = PaginationSchema.parse(req.query);
    const { items, total } = await collectionsService.listCollectionDeals(id, req.user?.id, page, limit);
    return reply.send(ok(items, pageMeta(total, page, limit)));
  });

  app.post('/collections/:id/deals', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = AddToCollectionSchema.parse(req.body);
    return reply.status(201).send(ok(await collectionsService.addDealToCollection(user.id, id, body.deal_id)));
  });

  app.delete('/collections/:id/deals/:dealId', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const params = z.object({ id: UuidSchema, dealId: UuidSchema }).parse(req.params);
    await collectionsService.removeDealFromCollection(user.id, params.id, params.dealId);
    return reply.send(ok({ deleted: true }));
  });

  // ---------- النقاط ----------
  app.get('/users/me/points', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const { page, limit } = PaginationSchema.parse(req.query);
    const { balance, total, items } = await getPoints(user.id, page, limit);
    return reply.send(ok({ balance, history: items }, pageMeta(total, page, limit)));
  });

  // ---------- تقييم المتاجر ----------
  app.get('/stores/:id/reviews', async (req, reply) => {
    const { id } = IdParam.parse(req.params);
    const { page, limit } = PaginationSchema.parse(req.query);
    const result = await reviewsService.getStoreReviews(id, page, limit);
    return reply.send(ok({ average_rating: result.average_rating, reviews_count: result.reviews_count, reviews: result.items }, pageMeta(result.total, page, limit)));
  });

  app.post('/stores/:id/reviews', { preHandler: [requireAuth, writeRateLimit] }, async (req, reply) => {
    const user = requireUser(req);
    const { id } = IdParam.parse(req.params);
    const body = StoreReviewSchema.parse(req.body);
    const result = await reviewsService.upsertReview(user.id, id, body);
    return reply.status(201).send(ok(result));
  });

  app.delete('/stores/:id/reviews/:reviewId', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    const params = z.object({ id: UuidSchema, reviewId: UuidSchema }).parse(req.params);
    await reviewsService.deleteReview(user.id, params.id, params.reviewId);
    return reply.send(ok({ deleted: true }));
  });
}
