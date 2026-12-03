'use client';

import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import {
  ApiError,
  createCuratedDeal,
  formatDateTime,
  getAdminQueue,
  listCategories,
  listDeals,
  timeLeft,
  type Category,
  type Deal,
  type Store,
} from '@/lib/api';
import DataTable from '@/components/DataTable';
import StatusBadge from '@/components/StatusBadge';
import { ActionBanner, ErrorState, LoadingState } from '@/components/States';

export default function SeedPage() {
  const [stores, setStores] = useState<Store[]>([]);
  const [categories, setCategories] = useState<Category[]>([]);
  const [recent, setRecent] = useState<Deal[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [banner, setBanner] = useState<{ kind: 'success' | 'error'; message: string } | null>(null);

  // حقول النموذج
  const [storeId, setStoreId] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [terms, setTerms] = useState('');
  const [dealType, setDealType] = useState<'in_store' | 'online' | 'both'>('both');
  const [originalPrice, setOriginalPrice] = useState('');
  const [discountedPrice, setDiscountedPrice] = useState('');
  const [promoCode, setPromoCode] = useState('');
  const [startsAt, setStartsAt] = useState('');
  const [expiresAt, setExpiresAt] = useState('');
  const [isFeatured, setIsFeatured] = useState(false);
  const [geoPush, setGeoPush] = useState(false);

  const discount = useMemo(() => {
    const o = Number(originalPrice);
    const d = Number(discountedPrice);
    if (!o || !d || d >= o) return null;
    return Math.round(((o - d) / o) * 100);
  }, [originalPrice, discountedPrice]);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [queue, cats, deals] = await Promise.all([
        getAdminQueue(),
        listCategories(),
        listDeals({ sort: 'latest', per_page: 8 }),
      ]);
      setStores(queue.stores);
      setCategories(cats.filter((c) => c.is_active));
      setRecent(deals.data);
      if (queue.stores.length > 0) setStoreId((prev) => prev || queue.stores[0].id);
      if (cats.length > 0) setCategoryId((prev) => prev || cats[0].id);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'حدث خطأ غير متوقع');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setBanner(null);
    const o = Number(originalPrice);
    const d = Number(discountedPrice);
    if (o && d && d >= o) {
      setBanner({ kind: 'error', message: 'السعر بعد الخصم يجب أن يكون أقل من السعر الأصلي — الخصم الوهمي مرفوض.' });
      return;
    }
    if (new Date(expiresAt).getTime() <= new Date(startsAt || Date.now()).getTime()) {
      setBanner({ kind: 'error', message: 'تاريخ الانتهاء يجب أن يكون بعد تاريخ البدء.' });
      return;
    }
    setBusy(true);
    try {
      const deal = await createCuratedDeal({
        store_id: storeId,
        category_id: categoryId,
        title_ar: title.trim(),
        description_ar: description.trim(),
        terms_ar: terms.trim() || undefined,
        deal_type: dealType,
        original_price: o || null,
        discounted_price: d || null,
        promo_code: promoCode.trim() || undefined,
        starts_at: startsAt ? new Date(startsAt).toISOString() : new Date().toISOString(),
        expires_at: new Date(expiresAt).toISOString(),
        is_featured: isFeatured,
        geo_push_enabled: geoPush,
      });
      setBanner({ kind: 'success', message: `نُشر العرض المنسّق «${deal.title_ar}» بنجاح وأصبح ظاهراً للمتسوقين.` });
      setRecent((prev) => [deal, ...prev].slice(0, 8));
      setTitle('');
      setDescription('');
      setTerms('');
      setPromoCode('');
      setOriginalPrice('');
      setDiscountedPrice('');
      setExpiresAt('');
      setIsFeatured(false);
      setGeoPush(false);
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر نشر العرض' });
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          النشر المنسّق
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          انشر عروضاً منسّقة نيابة عن المتاجر — قبل أن يطالب أصحابها بحساباتهم —
          لتعبئة المنصة بمحتوى حقيقي موثوق منذ اليوم الأول.
        </p>
      </div>

      {banner && (
        <ActionBanner kind={banner.kind} message={banner.message} onClose={() => setBanner(null)} />
      )}

      {loading ? (
        <LoadingState label="جارٍ تحميل المتاجر والتصنيفات…" />
      ) : error ? (
        <ErrorState message={error} onRetry={() => void load()} />
      ) : (
        <div className="grid gap-6 lg:grid-cols-5">
          <form onSubmit={(e) => void handleSubmit(e)} className="card space-y-5 p-6 lg:col-span-3">
            <h2 className="text-lg font-black text-ink-900">عرض منسّق جديد</h2>

            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label className="label" htmlFor="seed-store">المتجر *</label>
                <select id="seed-store" className="input" value={storeId} onChange={(e) => setStoreId(e.target.value)} required>
                  {stores.length === 0 && <option value="">لا توجد متاجر — وثّق متجراً أولاً</option>}
                  {stores.map((s) => (
                    <option key={s.id} value={s.id}>
                      {s.name_ar} {s.verification_status === 'pending' ? '(بانتظار التوثيق)' : ''}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="label" htmlFor="seed-category">التصنيف *</label>
                <select id="seed-category" className="input" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} required>
                  {categories.map((c) => (
                    <option key={c.id} value={c.id}>{c.name_ar}</option>
                  ))}
                </select>
              </div>
            </div>

            <div>
              <label className="label" htmlFor="seed-title">عنوان العرض *</label>
              <input id="seed-title" className="input" value={title} onChange={(e) => setTitle(e.target.value)} required maxLength={120} placeholder="مثال: خصم 50% على جميع العطور" />
            </div>

            <div>
              <label className="label" htmlFor="seed-desc">الوصف *</label>
              <textarea id="seed-desc" className="input min-h-24 resize-y" value={description} onChange={(e) => setDescription(e.target.value)} required maxLength={1000} placeholder="اشرح العرض بوضوح: ماذا يشمل؟ وأين يسري؟" />
            </div>

            <div>
              <label className="label" htmlFor="seed-terms">الشروط والاستثناءات</label>
              <textarea id="seed-terms" className="input min-h-20 resize-y" value={terms} onChange={(e) => setTerms(e.target.value)} maxLength={1000} placeholder="مثال: يسري داخل الفرع فقط، ولا يشمل العطور المخفّضة مسبقاً" />
            </div>

            <div>
              <span className="label">نوع العرض *</span>
              <div className="flex flex-wrap gap-2" role="radiogroup" aria-label="نوع العرض">
                {(
                  [
                    ['in_store', 'داخل المتجر'],
                    ['online', 'أونلاين'],
                    ['both', 'كلاهما'],
                  ] as const
                ).map(([value, label]) => (
                  <button
                    key={value}
                    type="button"
                    role="radio"
                    aria-checked={dealType === value}
                    onClick={() => setDealType(value)}
                    className={`rounded-xl border px-4 py-2.5 text-sm font-bold transition ${
                      dealType === value
                        ? 'border-brand-600 bg-brand-600 text-white'
                        : 'border-ink-200 bg-white text-ink-700 hover:bg-ink-50'
                    }`}
                  >
                    {label}
                  </button>
                ))}
              </div>
            </div>

            <div className="grid gap-4 sm:grid-cols-3">
              <div>
                <label className="label" htmlFor="seed-original">السعر الأصلي (ر.س)</label>
                <input id="seed-original" type="number" min="0" step="0.01" className="input" dir="ltr" value={originalPrice} onChange={(e) => setOriginalPrice(e.target.value)} placeholder="299" />
              </div>
              <div>
                <label className="label" htmlFor="seed-discounted">السعر بعد الخصم (ر.س)</label>
                <input id="seed-discounted" type="number" min="0" step="0.01" className="input" dir="ltr" value={discountedPrice} onChange={(e) => setDiscountedPrice(e.target.value)} placeholder="149.50" />
              </div>
              <div>
                <label className="label" htmlFor="seed-code">كود الخصم</label>
                <input id="seed-code" className="input" dir="ltr" value={promoCode} onChange={(e) => setPromoCode(e.target.value.toUpperCase())} placeholder="NEBRA50" />
              </div>
            </div>

            {discount !== null && (
              <p className="rounded-xl bg-emerald-50 px-3.5 py-2.5 text-sm font-black text-emerald-700">
                نسبة الخصم المحسوبة تلقائياً: {discount}%
              </p>
            )}
            {originalPrice && discountedPrice && discount === null && (
              <p className="rounded-xl bg-red-50 px-3.5 py-2.5 text-sm font-bold text-red-700">
                تنبيه: السعر بعد الخصم يجب أن يكون أقل من السعر الأصلي.
              </p>
            )}

            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label className="label" htmlFor="seed-starts">تاريخ البدء</label>
                <input id="seed-starts" type="datetime-local" className="input" dir="ltr" value={startsAt} onChange={(e) => setStartsAt(e.target.value)} />
              </div>
              <div>
                <label className="label" htmlFor="seed-expires">تاريخ الانتهاء *</label>
                <input id="seed-expires" type="datetime-local" className="input" dir="ltr" value={expiresAt} onChange={(e) => setExpiresAt(e.target.value)} required />
              </div>
            </div>

            <div className="flex flex-wrap gap-4">
              <label className="flex cursor-pointer items-center gap-2 text-sm font-bold text-ink-700">
                <input type="checkbox" checked={isFeatured} onChange={(e) => setIsFeatured(e.target.checked)} className="h-4 w-4 accent-brand-600" />
                تثبيت في الواجهة المميزة
              </label>
              <label className="flex cursor-pointer items-center gap-2 text-sm font-bold text-ink-700">
                <input type="checkbox" checked={geoPush} onChange={(e) => setGeoPush(e.target.checked)} className="h-4 w-4 accent-brand-600" />
                تفعيل التنبيه الجغرافي حول الفروع
              </label>
            </div>

            <button type="submit" className="btn-primary w-full" disabled={busy || stores.length === 0}>
              {busy ? 'جارٍ النشر…' : 'نشر العرض المنسّق'}
            </button>
          </form>

          <div className="lg:col-span-2">
            <h2 className="mb-3 text-lg font-black text-ink-900">أحدث العروض المنشورة</h2>
            <DataTable
              columns={[
                {
                  key: 'deal',
                  header: 'العرض',
                  render: (d) => (
                    <div>
                      <p className="font-black text-ink-900">{d.title_ar}</p>
                      <p className="text-xs text-ink-400">{d.store_name_ar ?? '—'}</p>
                    </div>
                  ),
                },
                {
                  key: 'discount',
                  header: 'الخصم',
                  render: (d) => `${d.discount_percentage}%`,
                },
                {
                  key: 'status',
                  header: 'الحالة',
                  render: (d) => <StatusBadge status={d.status} />,
                },
                {
                  key: 'expires',
                  header: 'الانتهاء',
                  render: (d) => (
                    <span className="text-xs font-bold">{timeLeft(d.expires_at)}</span>
                  ),
                },
              ]}
              rows={recent}
              rowKey={(d) => d.id}
              emptyTitle="لا توجد عروض منشورة بعد"
              emptyHint="انشر أول عرض منسّق من النموذج وسيظهر هنا فوراً."
            />
            <p className="mt-3 text-xs leading-relaxed text-ink-400">
              آخر تحديث للبيانات: {recent.length > 0 ? formatDateTime(recent[0].created_at) : '—'}
            </p>
          </div>
        </div>
      )}
    </div>
  );
}
