import { z } from 'zod';
import { LatSchema, LngSchema } from './geo.js';
import { PaginationSchema } from './pagination.js';

export const UuidSchema = z.string().uuid('معرّف غير صالح');
export const SaudiPhoneSchema = z
  .string()
  .regex(/^\+9665\d{8}$/, 'رقم الجوال يجب أن يكون بصيغة +9665XXXXXXXX');
export const PasswordSchema = z.string().min(8, 'كلمة المرور 8 أحرف على الأقل').max(128);

// ---- Auth ----
export const OtpSendSchema = z.object({ phone: SaudiPhoneSchema });
export const OtpVerifySchema = z.object({
  phone: SaudiPhoneSchema,
  code: z.string().regex(/^\d{6}$/, 'الرمز 6 أرقام'),
  full_name: z.string().trim().min(2).max(200).optional(),
});
export const EmailLoginSchema = z.object({
  email: z.string().email('بريد غير صالح'),
  password: z.string().min(1),
});
export const SocialAuthSchema = z.object({
  provider: z.enum(['apple', 'google']),
  id_token: z.string().min(10),
  full_name: z.string().trim().min(2).max(200).optional(),
  email: z.string().email().optional(),
});
export const RefreshSchema = z.object({ refresh_token: z.string().min(10) });

// ---- Geo / taxonomy ----
export const ReverseGeocodeSchema = z.object({ lat: LatSchema, lng: LngSchema });
export const HeartbeatSchema = z.object({
  lat: LatSchema,
  lng: LngSchema,
  accuracy_meters: z.number().min(0).max(100_000).optional(),
});

// ---- Deals ----
export const DealSortSchema = z.enum(['latest', 'highest_discount', 'popular', 'ending_soon']).default('latest');
export const DealsQuerySchema = PaginationSchema.extend({
  city: UuidSchema.optional(),
  district: UuidSchema.optional(),
  category: UuidSchema.optional(),
  sort: DealSortSchema,
  search: z.string().trim().max(200).optional(),
  min_discount: z.coerce.number().int().min(0).max(100).optional(),
  deal_type: z.enum(['in_store', 'online', 'both']).optional(),
  verified_only: z.enum(['true', 'false']).transform((v) => v === 'true').optional(),
  lat: z.coerce.number().min(-90).max(90).optional(),
  lng: z.coerce.number().min(-180).max(180).optional(),
  radius: z.coerce.number().int().min(100).max(100_000).default(5000),
});
export const NearbyQuerySchema = PaginationSchema.extend({
  lat: z.coerce.number().min(-90).max(90),
  lng: z.coerce.number().min(-180).max(180),
  radius: z.coerce.number().int().min(100).max(100_000).default(5000),
  category: UuidSchema.optional(),
  min_discount: z.coerce.number().int().min(0).max(100).optional(),
});
export const TrackSchema = z.object({
  type: z.enum(['view', 'copy_code', 'map_click', 'external_click']),
});
export const VoteSchema = z.object({ vote_type: z.enum(['valid', 'expired_or_fake']) });
export const CommentSchema = z.object({
  content: z.string().trim().min(1, 'التعليق فارغ').max(2000),
});
export const SaveSchema = z.object({ saved: z.boolean().default(true) });

// ---- Alerts ----
export const CreateAlertSchema = z.object({
  alert_type: z.enum(['keyword', 'store', 'category']),
  keyword: z.string().trim().min(2).max(200).optional(),
  target_id: UuidSchema.optional(),
  min_discount_percentage: z.number().int().min(0).max(100).optional(),
  city_id: UuidSchema.optional(),
}).refine((v) => (v.alert_type === 'keyword' ? !!v.keyword : !!v.target_id), {
  message: 'keyword مطلوب لتنبيه الكلمة، و target_id مطلوب لتنبيه المتجر/الفئة',
});
export const NotificationSettingsSchema = z.object({
  geo_alerts_enabled: z.boolean().optional(),
  geo_radius_meters: z.number().int().min(100).max(50_000).optional(),
  max_daily_geo_pushes: z.number().int().min(0).max(10).optional(),
  quiet_hours_start: z.string().regex(/^\d{2}:\d{2}$/).optional(),
  quiet_hours_end: z.string().regex(/^\d{2}:\d{2}$/).optional(),
  enabled_category_ids: z.array(UuidSchema).optional(),
  fcm_tokens: z.array(z.string().min(10)).optional(),
});

// ---- Merchant ----
export const RegisterStoreSchema = z.object({
  name_ar: z.string().trim().min(2).max(200),
  name_en: z.string().trim().min(2).max(200).optional(),
  bio_ar: z.string().trim().max(2000).optional(),
  category_id: UuidSchema,
  website_url: z.string().url().optional(),
  instagram_handle: z.string().trim().max(100).optional(),
  tiktok_handle: z.string().trim().max(100).optional(),
  snapchat_handle: z.string().trim().max(100).optional(),
  whatsapp_number: SaudiPhoneSchema.optional(),
  logo_url: z.string().url().optional(),
  cover_url: z.string().url().optional(),
});
export const CreateBranchSchema = z.object({
  store_id: UuidSchema,
  branch_name_ar: z.string().trim().min(2).max(200),
  city_id: UuidSchema,
  district_id: UuidSchema.optional(),
  street_name_ar: z.string().trim().max(300).optional(),
  formatted_address: z.string().trim().max(500).optional(),
  lat: LatSchema,
  lng: LngSchema,
  working_hours: z.record(z.string(), z.string()).optional(),
  phone: z.string().trim().max(20).optional(),
});
const CreateDealBase = z.object({
  store_id: UuidSchema,
  category_id: UuidSchema.optional(),
  title_ar: z.string().trim().min(3).max(300),
  description_ar: z.string().trim().max(5000).default(''),
  terms_ar: z.string().trim().max(5000).default(''),
  images: z.array(z.string().url()).max(10).default([]),
  deal_type: z.enum(['in_store', 'online', 'both']).default('in_store'),
  original_price: z.number().positive().optional(),
  discounted_price: z.number().positive().optional(),
  discount_percentage: z.number().int().min(0).max(100),
  promo_code: z.string().trim().max(50).optional(),
  external_url: z.string().url().optional(),
  applies_to_all_branches: z.boolean().default(true),
  branch_ids: z.array(UuidSchema).default([]),
  tags: z.array(z.string().max(50)).max(10).default([]),
  geo_push_enabled: z.boolean().default(false),
  geo_push_radius_meters: z.number().int().min(100).max(50_000).default(1000),
  starts_at: z.string().datetime().optional(),
  expires_at: z.string().datetime(),
});

function checkDealPrices(v: {
  original_price?: number; discounted_price?: number; discount_percentage?: number;
}): boolean {
  if (v.discounted_price !== undefined && v.original_price !== undefined) {
    if (v.discounted_price >= v.original_price) return false;
    if (v.discount_percentage !== undefined) {
      const expected = Math.round((1 - v.discounted_price / v.original_price) * 100);
      if (Math.abs(expected - v.discount_percentage) > 2) return false;
    }
  }
  return true;
}

export const CreateDealSchema = CreateDealBase.refine(checkDealPrices, {
  message: 'السعر بعد الخصم يجب أن يكون أقل من الأصلي ونسبة الخصم مطابقة للسعرين (±2%)',
  path: ['discounted_price'],
});

/** Partial update schema: built from the un-refined base (Zod v4 forbids .partial() on refined schemas). */
export const UpdateDealSchema = CreateDealBase.partial()
  .omit({ store_id: true })
  .refine(checkDealPrices, {
    message: 'السعر بعد الخصم يجب أن يكون أقل من الأصلي ونسبة الخصم مطابقة للسعرين (±2%)',
    path: ['discounted_price'],
  });
export const PromoteDealSchema = z.object({
  package_id: UuidSchema,
  payment_source: z.enum(['apple_iap', 'google_iap', 'web_portal', 'admin_grant']),
  transaction_ref: z.string().trim().max(300).optional(),
});

// ---- Advanced: price history / price-drop / collections / reviews / discovery ----
export const PriceDropAlertSchema = z.object({
  deal_id: UuidSchema,
  target_price: z.number().positive().optional(),
  min_drop_percent: z.number().int().min(1).max(99).optional(),
}).refine((v) => v.target_price !== undefined || v.min_drop_percent !== undefined, {
  message: 'حدد target_price أو min_drop_percent واحداً على الأقل',
});
export const CollectionSchema = z.object({
  name_ar: z.string().trim().min(1).max(200),
  description: z.string().trim().max(2000).optional(),
  is_public: z.boolean().default(false),
});
export const UpdateCollectionSchema = z.object({
  name_ar: z.string().trim().min(1).max(200).optional(),
  description: z.string().trim().max(2000).optional(),
  is_public: z.boolean().optional(),
}).refine((v) => Object.keys(v).length > 0, { message: 'لا يوجد ما يُحدَّث' });
export const AddToCollectionSchema = z.object({ deal_id: UuidSchema });
export const StoreReviewSchema = z.object({
  rating: z.number().int().min(1).max(5),
  content: z.string().trim().max(2000).optional(),
  photos: z.array(z.string().url()).max(5).default([]),
});
export const CompareQuerySchema = z.object({
  ids: z.string().trim().min(1).transform((s) => s.split(',').map((x) => x.trim()).filter(Boolean))
    .refine((arr) => arr.length >= 2 && arr.length <= 4, { message: 'قارن بين عرضين و4 عروض' })
    .refine((arr) => arr.every((id) => /^[0-9a-f-]{36}$/i.test(id)), { message: 'معرّف عرض غير صالح' }),
  lat: z.coerce.number().min(-90).max(90).optional(),
  lng: z.coerce.number().min(-180).max(180).optional(),
});
export const BarcodeQuerySchema = z.object({ code: z.string().trim().min(1).max(200) });
export const RecommendedQuerySchema = PaginationSchema.extend({
  lat: z.coerce.number().min(-90).max(90).optional(),
  lng: z.coerce.number().min(-180).max(180).optional(),
});

// ---- Reports / admin ----
export const CreateReportSchema = z.object({
  target_type: z.enum(['deal', 'comment', 'store']),
  target_id: UuidSchema,
  reason: z.enum(['expired', 'fake_discount', 'spam', 'inappropriate', 'wrong_location']),
  notes: z.string().trim().max(2000).optional(),
});
export const VerifyStoreSchema = z.object({
  status: z.enum(['verified', 'rejected']),
  badges: z.array(z.string().max(50)).optional(),
});
// CreateDealSchema already requires store_id; Zod v4 forbids .extend() on refined schemas.
export const CuratedDealSchema = CreateDealSchema;
