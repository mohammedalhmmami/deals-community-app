import type { FastifyRequest, FastifyReply } from 'fastify';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { ApiError, unauthorized, forbidden } from '../utils/errors.js';

export type Role = 'shopper' | 'merchant' | 'admin';

export interface AuthUser {
  id: string;
  role: Role;
  email: string | null;
  phone: string | null;
}

export interface AccessTokenPayload {
  sub: string;
  role: Role;
  email: string | null;
  phone: string | null;
  type: 'access';
}

export interface RefreshTokenPayload {
  sub: string;
  type: 'refresh';
  jti: string;
}

declare module 'fastify' {
  interface FastifyRequest {
    user?: AuthUser;
    requestId: string;
  }
}

export function signAccessToken(user: AuthUser): string {
  const payload: AccessTokenPayload = {
    sub: user.id,
    role: user.role,
    email: user.email,
    phone: user.phone,
    type: 'access',
  };
  return jwt.sign(payload, env.JWT_SECRET, { expiresIn: env.JWT_ACCESS_EXPIRES_IN } as jwt.SignOptions);
}

export function signRefreshToken(userId: string, jti: string): string {
  const payload: RefreshTokenPayload = { sub: userId, type: 'refresh', jti };
  return jwt.sign(payload, env.JWT_SECRET, { expiresIn: env.JWT_REFRESH_EXPIRES_IN } as jwt.SignOptions);
}

export function verifyAccessToken(token: string): AuthUser {
  let decoded: unknown;
  try {
    decoded = jwt.verify(token, env.JWT_SECRET);
  } catch {
    throw unauthorized('رمز الدخول غير صالح أو منتهٍ');
  }
  if (typeof decoded !== 'object' || decoded === null) throw unauthorized('رمز الدخول غير صالح');
  const p = decoded as Record<string, unknown>;
  if (p['type'] !== 'access' || typeof p['sub'] !== 'string') throw unauthorized('رمز الدخول غير صالح');
  const role = p['role'];
  if (role !== 'shopper' && role !== 'merchant' && role !== 'admin') throw unauthorized('رمز الدخول غير صالح');
  return {
    id: p['sub'],
    role,
    email: typeof p['email'] === 'string' ? p['email'] : null,
    phone: typeof p['phone'] === 'string' ? p['phone'] : null,
  };
}

/** Optional auth: populates req.user when a valid Bearer token is present, never rejects guests. */
export async function optionalAuth(req: FastifyRequest): Promise<void> {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) return;
  try {
    req.user = verifyAccessToken(header.slice(7));
  } catch {
    // Guest continues unauthenticated; protected routes use requireAuth separately.
    req.user = undefined;
  }
}

/** Required auth — 401 when missing/invalid. */
export async function requireAuth(req: FastifyRequest, _reply: FastifyReply): Promise<void> {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) throw unauthorized();
  req.user = verifyAccessToken(header.slice(7));
}

/** Role guard factory — use after requireAuth. */
export function requireRole(...roles: Role[]) {
  return async (req: FastifyRequest, _reply: FastifyReply): Promise<void> => {
    if (!req.user) throw unauthorized();
    if (!roles.includes(req.user.role)) throw forbidden('هذا الإجراء يتطلب صلاحية أعلى');
  };
}

export function requireUser(req: FastifyRequest): AuthUser {
  if (!req.user) throw unauthorized();
  return req.user;
}

/** Banned-user check helper for services (DB flag). */
export function assertNotBanned(isBanned: boolean): void {
  if (isBanned) throw new ApiError('FORBIDDEN', 'تم إيقاف هذا الحساب، تواصل مع الدعم');
}
