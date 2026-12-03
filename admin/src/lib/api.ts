/**
 * عميل الـ API للوحة تحكم الإدارة.
 *
 * القاعدة: `NEXT_PUBLIC_API_URL` (الافتراضي http://localhost:3000/api/v1).
 * التوكن: JWT يُحفظ في localStorage بعد تسجيل الدخول ويُرسل في كل طلب.
 * كل الدوال تنادي الـ API الحقيقي — لا بيانات وهمية ولا قوائم ثابتة.
 */

// ---------------------------------------------------------------------------
// الأنواع (مطابقة لمخطط قاعدة البيانات في database/migrations)
// ---------------------------------------------------------------------------

export type Role = 'shopper' | 'merchant' | 'admin';
export type VerificationStatus = 'pending' | 'verified' | 'rejected';
export type DealStatus =
  | 'draft'
  | 'pending_review'
  | 'active'
  | 'paused'
  | 'expired'
  | 'rejected';
export type ReportStatus = 'open' | 'resolved' | 'dismissed';
export type ReportReason =
  | 'expired'
  | 'fake_discount'
  | 'spam'
  | 'inappropriate'
  | 'wrong_location';

export interface User {
  id: string;
  full_name: string | null;
  email: string | null;
  phone: string | null;
  role: Role;
  points_balance: number;
  referral_code: string | null;
  is_verified: boolean;
  is_banned: boolean;
  created_at: string;
}

export interface Store {
  id: string;
  owner_user_id: string;
  name_ar: string;
  name_en: string | null;
  slug: string;
  logo_url: string | null;
  cover_url: string | null;
  bio_ar: string | null;
  category_id: string | null;
  category_name_ar?: string | null;
  website_url: string | null;
  instagram_handle: string | null;
  tiktok_handle: string | null;
  whatsapp_number: string | null;
  verification_status: VerificationStatus;
  badges: string[];
  credibility_score: number;
  total_deals_count: number;
  created_at: string;
  owner_name?: string | null;
  owner_phone?: string | null;
}

export interface Deal {
  id: string;
  store_id: string;
  store_name_ar?: string;
  store_logo_url?: string | null;
  category_id: string | null;
  category_name_ar?: string | null;
  title_ar: string;
  description_ar: string | null;
  terms_ar: string | null;
  images: string[];
  deal_type: 'in_store' | 'online' | 'both';
  original_price: number | null;
  discounted_price: number | null;
  discount_percentage: number;
  promo_code: string | null;
  status: DealStatus;
  is_featured: boolean;
  starts_at: string;
  expires_at: string;
  views_count: number;
  code_copies_count: number;
  map_clicks_count: number;
  valid_votes_count: number;
  expired_votes_count: number;
  created_at: string;
}

export interface Report {
  id: string;
  reporter_user_id: string;
  reporter_name?: string | null;
  target_type: 'deal' | 'comment' | 'store';
  target_id: string;
  target_title?: string | null;
  reason: ReportReason;
  notes: string | null;
  status: ReportStatus;
  created_at: string;
}

export interface City {
  id: string;
  name_ar: string;
  name_en: string;
  is_active: boolean;
  districts_count?: number;
}

export interface District {
  id: string;
  city_id: string;
  name_ar: string;
  name_en: string;
}

export interface Category {
  id: string;
  name_ar: string;
  name_en: string;
  icon_name: string | null;
  color_hex: string | null;
  sort_order: number;
  is_active: boolean;
  deals_count?: number;
}

export interface Affiliate {
  id: string;
  user_id: string;
  user_name?: string | null;
  user_phone?: string | null;
  referral_code: string;
  commission_rate: number;
  total_stores_referred: number;
  total_earnings_sar: number;
  created_at: string;
}

export interface AdminStats {
  active_deals: number;
  total_stores: number;
  pending_stores: number;
  total_users: number;
  open_reports: number;
  pending_deals: number;
  total_views: number;
  total_code_copies: number;
}

export interface AdminQueue {
  stores: Store[];
  deals: Deal[];
  reports: Report[];
  stats?: Partial<AdminStats>;
}

export interface Paginated<T> {
  data: T[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface AuthResult {
  token: string;
  user: User;
}

// ---------------------------------------------------------------------------
// التوكن
// ---------------------------------------------------------------------------

const TOKEN_KEY =
  process.env.NEXT_PUBLIC_TOKEN_KEY || 'deals_admin_token';

export function getToken(): string | null {
  if (typeof window === 'undefined') return null;
  return window.localStorage.getItem(TOKEN_KEY);
}

export function setToken(token: string): void {
  window.localStorage.setItem(TOKEN_KEY, token);
}

export function clearToken(): void {
  window.localStorage.removeItem(TOKEN_KEY);
}

// ---------------------------------------------------------------------------
// طبقة الطلبات
// ---------------------------------------------------------------------------

export class ApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
  }
}

const API_BASE =
  process.env.NEXT_PUBLIC_API_URL || 'http://localhost:3000/api/v1';

async function request<T>(
  path: string,
  init: RequestInit = {},
): Promise<T> {
  const token = getToken();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...(init.headers as Record<string, string> | undefined),
  };
  if (token) headers.Authorization = `Bearer ${token}`;

  let res: Response;
  try {
    res = await fetch(`${API_BASE}${path}`, { ...init, headers });
  } catch {
    throw new ApiError(
      0,
      'تعذّر الاتصال بالخادم — تأكد أن الـ Backend يعمل على ' + API_BASE,
    );
  }

  if (res.status === 401) {
    clearToken();
    throw new ApiError(401, 'انتهت الجلسة — سجّل الدخول مجدداً');
  }

  const body = (await res.json().catch(() => null)) as
    | { data?: T; message?: string; error?: string }
    | T
    | null;

  if (!res.ok) {
    const message =
      (body && typeof body === 'object' && 'message' in body && body.message) ||
      (body && typeof body === 'object' && 'error' in body && body.error) ||
      `خطأ من الخادم (HTTP ${res.status})`;
    throw new ApiError(res.status, String(message));
  }

  if (body && typeof body === 'object' && 'data' in body) {
    return (body as { data: T }).data;
  }
  return body as T;
}

function qs(params: Record<string, string | number | boolean | undefined>): string {
  const entries = Object.entries(params).filter(
    ([, v]) => v !== undefined && v !== '' && v !== null,
  );
  if (entries.length === 0) return '';
  return (
    '?' +
    entries
      .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`)
      .join('&')
  );
}

// ---------------------------------------------------------------------------
// المصادقة — POST /auth/otp/send ، POST /auth/otp/verify ، POST /auth/refresh
// ---------------------------------------------------------------------------

export function sendOtp(phone: string): Promise<{ sent: boolean }> {
  return request('/auth/otp/send', {
    method: 'POST',
    body: JSON.stringify({ phone }),
  });
}

export async function verifyOtp(
  phone: string,
  code: string,
): Promise<AuthResult> {
  const result = await request<AuthResult>('/auth/otp/verify', {
    method: 'POST',
    body: JSON.stringify({ phone, code }),
  });
  if (result.user.role !== 'admin') {
    throw new ApiError(403, 'هذا الحساب ليس حساب مدير — الدخول للوحة الإدارة للمدراء فقط');
  }
  setToken(result.token);
  return result;
}

export function refreshToken(): Promise<AuthResult> {
  return request('/auth/refresh', { method: 'POST' });
}

export function deleteOwnAccount(): Promise<void> {
  return request('/auth/account', { method: 'DELETE' });
}

// ---------------------------------------------------------------------------
// لوحة التحكم وطوابير الإشراف — GET /admin/queue ، GET /admin/stats
// ---------------------------------------------------------------------------

export function getAdminQueue(): Promise<AdminQueue> {
  return request('/admin/queue');
}

/**
 * إحصاءات اللوحة. إن لم يوفّر الخادم /admin/stats (404) تُشتق الأرقام
 * من طابور الإشراف وقائمة العروض النشطة — بلا أرقام وهمية.
 */
export async function getAdminStats(): Promise<AdminStats> {
  try {
    return await request<AdminStats>('/admin/stats');
  } catch (err) {
    if (err instanceof ApiError && err.status === 404) {
      const queue = await getAdminQueue();
      const active = await listDeals({ status: 'active', per_page: 1 });
      return {
        active_deals: active.total,
        total_stores:
          queue.stats?.total_stores ?? queue.stores.length,
        pending_stores: queue.stores.filter(
          (s) => s.verification_status === 'pending',
        ).length,
        total_users: queue.stats?.total_users ?? 0,
        open_reports: queue.reports.filter((r) => r.status === 'open').length,
        pending_deals: queue.deals.filter(
          (d) => d.status === 'pending_review',
        ).length,
        total_views: queue.deals.reduce((a, d) => a + d.views_count, 0),
        total_code_copies: queue.deals.reduce(
          (a, d) => a + d.code_copies_count,
          0,
        ),
      };
    }
    throw err;
  }
}

// ---------------------------------------------------------------------------
// المتاجر — POST /admin/stores/:id/verify
// ---------------------------------------------------------------------------

export function verifyStore(
  storeId: string,
  payload: { verification_status: 'verified' | 'rejected'; badges?: string[]; note?: string },
): Promise<Store> {
  return request(`/admin/stores/${storeId}/verify`, {
    method: 'POST',
    body: JSON.stringify(payload),
  });
}

// ---------------------------------------------------------------------------
// العروض — GET /deals ، PATCH /admin/deals/:id ، POST /admin/deals/curated
// ---------------------------------------------------------------------------

export interface DealFilters {
  city?: string;
  district?: string;
  category?: string;
  status?: DealStatus | string;
  search?: string;
  min_discount?: number;
  sort?: 'latest' | 'discount' | 'popular' | 'ending_soon';
  page?: number;
  per_page?: number;
}

export function listDeals(filters: DealFilters = {}): Promise<Paginated<Deal>> {
  return request(`/deals${qs(filters as Record<string, string | number | undefined>)}`);
}

export function getDeal(id: string): Promise<Deal> {
  return request(`/deals/${id}`);
}

/** اعتماد / رفض / إيقاف عرض من طابور الإشراف. */
export function moderateDeal(
  dealId: string,
  status: 'active' | 'rejected' | 'paused',
  note?: string,
): Promise<Deal> {
  return request(`/admin/deals/${dealId}`, {
    method: 'PATCH',
    body: JSON.stringify({ status, note }),
  });
}

export interface CuratedDealInput {
  store_id: string;
  category_id: string;
  title_ar: string;
  description_ar: string;
  terms_ar?: string;
  deal_type: 'in_store' | 'online' | 'both';
  original_price?: number | null;
  discounted_price?: number | null;
  promo_code?: string;
  starts_at: string;
  expires_at: string;
  is_featured?: boolean;
  geo_push_enabled?: boolean;
}

/** نشر عرض منسّق نيابة عن متجر (قبل أن يطالب به مالكه). */
export function createCuratedDeal(input: CuratedDealInput): Promise<Deal> {
  return request('/admin/deals/curated', {
    method: 'POST',
    body: JSON.stringify(input),
  });
}

// ---------------------------------------------------------------------------
// البلاغات — POST /reports ، POST /admin/reports/:id/resolve
// ---------------------------------------------------------------------------

export function resolveReport(
  reportId: string,
  status: 'resolved' | 'dismissed',
  note?: string,
): Promise<Report> {
  return request(`/admin/reports/${reportId}/resolve`, {
    method: 'POST',
    body: JSON.stringify({ status, note }),
  });
}

// ---------------------------------------------------------------------------
// التصنيف الجغرافي — GET /cities ، GET /cities/:id/districts ، GET /categories
// ---------------------------------------------------------------------------

export function listCities(): Promise<City[]> {
  return request('/cities');
}

export function listDistricts(cityId: string): Promise<District[]> {
  return request(`/cities/${cityId}/districts`);
}

export function listCategories(): Promise<Category[]> {
  return request('/categories');
}

export function createCity(input: { name_ar: string; name_en: string }): Promise<City> {
  return request('/admin/cities', {
    method: 'POST',
    body: JSON.stringify(input),
  });
}

export function createDistrict(
  cityId: string,
  input: { name_ar: string; name_en: string },
): Promise<District> {
  return request(`/admin/cities/${cityId}/districts`, {
    method: 'POST',
    body: JSON.stringify(input),
  });
}

export function createCategory(input: {
  name_ar: string;
  name_en: string;
  icon_name?: string;
  color_hex?: string;
  sort_order?: number;
}): Promise<Category> {
  return request('/admin/categories', {
    method: 'POST',
    body: JSON.stringify(input),
  });
}

export function deleteCategory(categoryId: string): Promise<void> {
  return request(`/admin/categories/${categoryId}`, { method: 'DELETE' });
}

export function toggleCategory(
  categoryId: string,
  is_active: boolean,
): Promise<Category> {
  return request(`/admin/categories/${categoryId}`, {
    method: 'PATCH',
    body: JSON.stringify({ is_active }),
  });
}

// ---------------------------------------------------------------------------
// المسوّقون بالعمولة — GET /admin/affiliates
// ---------------------------------------------------------------------------

export function listAffiliates(): Promise<Affiliate[]> {
  return request('/admin/affiliates');
}

// ---------------------------------------------------------------------------
// أدوات عرض
// ---------------------------------------------------------------------------

export function formatSar(value: number | null | undefined): string {
  if (value === null || value === undefined) return '—';
  return `${value.toLocaleString('ar-SA')} ر.س`;
}

export function formatNumber(value: number | null | undefined): string {
  if (value === null || value === undefined) return '—';
  return value.toLocaleString('ar-SA');
}

export function formatDateTime(value: string | null | undefined): string {
  if (!value) return '—';
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return value;
  return d.toLocaleString('ar-SA', {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function timeLeft(expiresAt: string): string {
  const ms = new Date(expiresAt).getTime() - Date.now();
  if (ms <= 0) return 'منتهي';
  const h = Math.floor(ms / 3_600_000);
  if (h < 24) return `ينتهي خلال ${h} ساعة`;
  const d = Math.floor(h / 24);
  return `ينتهي خلال ${d} يوم`;
}
