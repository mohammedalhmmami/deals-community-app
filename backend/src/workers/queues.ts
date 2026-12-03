import { Queue } from 'bullmq';
import { Redis } from 'ioredis';
import { env } from '../config/env.js';

export const GEO_PUSH_QUEUE = 'geo-push';
export const EXPIRY_QUEUE = 'expiry';
export const PRICE_DROP_QUEUE = 'price-drop';

export interface GeoCheckInJob {
  userId: string;
  lat: number;
  lng: number;
  accuracyMeters: number | null;
}

let geoPushQueue: Queue<GeoCheckInJob> | null = null;
let expiryQueue: Queue | null = null;
let priceDropQueue: Queue | null = null;

function bullConnection(): Redis {
  // BullMQ requires maxRetriesPerRequest: null on its dedicated connection.
  return new Redis(env.REDIS_URL, { maxRetriesPerRequest: null });
}

export function getGeoPushQueue(): Queue<GeoCheckInJob> {
  if (!geoPushQueue) geoPushQueue = new Queue<GeoCheckInJob>(GEO_PUSH_QUEUE, { connection: bullConnection() });
  return geoPushQueue;
}

export function getExpiryQueue(): Queue {
  if (!expiryQueue) expiryQueue = new Queue(EXPIRY_QUEUE, { connection: bullConnection() });
  return expiryQueue;
}

export function getPriceDropQueue(): Queue {
  if (!priceDropQueue) priceDropQueue = new Queue(PRICE_DROP_QUEUE, { connection: bullConnection() });
  return priceDropQueue;
}

export async function scheduleRecurringJobs(): Promise<void> {
  const expiry = getExpiryQueue();
  await expiry.add('expire-deals', {}, {
    repeat: { every: 60_000 },
    jobId: 'expire-deals-every-minute',
  });
  const priceDrop = getPriceDropQueue();
  await priceDrop.add('price-snapshot', {}, {
    repeat: { every: 6 * 60 * 60 * 1000 },
    jobId: 'price-snapshot-every-6h',
  });
}
