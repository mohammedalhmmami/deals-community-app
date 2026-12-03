import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import * as authService from '../services/authService.js';
import { requireAuth, requireUser } from '../middleware/auth.js';
import { otpRateLimit, authRateLimit } from '../middleware/rateLimit.js';
import { ok } from '../utils/pagination.js';
import {
  OtpSendSchema, OtpVerifySchema, SocialAuthSchema, RefreshSchema, EmailLoginSchema,
} from '../utils/validation.js';

function parse<T>(schema: z.ZodType<T>, input: unknown): T {
  return schema.parse(input);
}

export async function authRoutes(app: FastifyInstance): Promise<void> {
  app.post('/auth/otp/send', { preHandler: otpRateLimit }, async (req, reply) => {
    const body = parse(OtpSendSchema, req.body);
    const result = await authService.sendOtp(body.phone);
    return reply.send(ok(result));
  });

  app.post('/auth/otp/verify', { preHandler: otpRateLimit }, async (req, reply) => {
    const body = parse(OtpVerifySchema, req.body);
    const result = await authService.verifyOtpAndLogin(body.phone, body.code, body.full_name);
    return reply.send(ok(result));
  });

  app.post('/auth/login', { preHandler: authRateLimit }, async (req, reply) => {
    const body = parse(EmailLoginSchema, req.body);
    const result = await authService.loginWithEmail(body.email, body.password);
    return reply.send(ok(result));
  });

  app.post('/auth/social', { preHandler: authRateLimit }, async (req, reply) => {
    const body = parse(SocialAuthSchema, req.body);
    const result = await authService.socialLogin(body.provider, body.id_token, body.full_name, body.email);
    return reply.send(ok(result));
  });

  app.post('/auth/refresh', async (req, reply) => {
    const body = parse(RefreshSchema, req.body);
    const result = await authService.refreshTokens(body.refresh_token);
    return reply.send(ok(result));
  });

  app.delete('/auth/account', { preHandler: requireAuth }, async (req, reply) => {
    const user = requireUser(req);
    await authService.deleteAccount(user.id);
    return reply.send(ok({ deleted: true }));
  });
}
