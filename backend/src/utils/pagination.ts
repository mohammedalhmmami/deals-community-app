import { z } from 'zod';

export const PaginationSchema = z.object({
  page: z.coerce.number().int().min(1).default(1),
  limit: z.coerce.number().int().min(1).max(100).default(20),
});

export interface PageMeta {
  page: number;
  limit: number;
  total: number;
  total_pages: number;
}

export function pageMeta(total: number, page: number, limit: number): PageMeta {
  return { page, limit, total, total_pages: Math.max(1, Math.ceil(total / limit)) };
}

export function offset(page: number, limit: number): number {
  return (page - 1) * limit;
}

export function ok<T>(data: T, meta?: PageMeta): { success: true; data: T; meta?: PageMeta } {
  return meta ? { success: true, data, meta } : { success: true, data };
}
