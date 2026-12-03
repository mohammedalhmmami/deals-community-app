import type { FastifyInstance, FastifyError, FastifyRequest, FastifyReply } from 'fastify';
import { ZodError } from 'zod';
import { ApiError } from '../utils/errors.js';
import { logger } from '../config/logger.js';

interface ErrorBody {
  success: false;
  error: { code: string; message: string; details?: unknown };
}

export function registerErrorHandler(app: FastifyInstance): void {
  app.setErrorHandler((error: FastifyError, req: FastifyRequest, reply: FastifyReply) => {
    // Zod validation failures thrown from services/routes
    if (error instanceof ZodError) {
      const body: ErrorBody = {
        success: false,
        error: {
          code: 'VALIDATION_ERROR',
          message: 'بيانات غير صالحة',
          details: error.issues.map((i) => ({ path: i.path.join('.'), message: i.message })),
        },
      };
      return reply.status(400).send(body);
    }
    if (error instanceof ApiError) {
      const body: ErrorBody = {
        success: false,
        error: { code: error.code, message: error.message, details: error.details },
      };
      return reply.status(error.status).send(body);
    }
    // Fastify validation / JSON parse errors
    if (error.validation) {
      const body: ErrorBody = {
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'بيانات الطلب غير صالحة', details: error.validation },
      };
      return reply.status(400).send(body);
    }
    const status = error.statusCode && error.statusCode >= 400 ? error.statusCode : 500;
    logger.error('unhandled error', {
      requestId: req.requestId,
      method: req.method,
      url: req.url,
      status,
      error: error.message,
      stack: process.env.NODE_ENV === 'production' ? undefined : error.stack,
    });
    const body: ErrorBody = {
      success: false,
      error: { code: 'INTERNAL_ERROR', message: 'حدث خطأ داخلي، حاول لاحقاً' },
    };
    return reply.status(status === 500 ? 500 : status).send(body);
  });

  app.setNotFoundHandler((_req: FastifyRequest, reply: FastifyReply) => {
    reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'المسار غير موجود' },
    });
  });
}
