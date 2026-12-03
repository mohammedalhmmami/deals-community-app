'use client';

import { useCallback, useEffect, useState, type FormEvent } from 'react';
import {
  ApiError,
  createCategory,
  createCity,
  createDistrict,
  deleteCategory,
  listCategories,
  listCities,
  listDistricts,
  toggleCategory,
  type Category,
  type City,
  type District,
} from '@/lib/api';
import DataTable from '@/components/DataTable';
import { ActionBanner, ErrorState, LoadingState } from '@/components/States';

type Tab = 'cities' | 'categories';

export default function CitiesPage() {
  const [tab, setTab] = useState<Tab>('cities');
  const [cities, setCities] = useState<City[]>([]);
  const [districts, setDistricts] = useState<Record<string, District[]>>({});
  const [categories, setCategories] = useState<Category[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [banner, setBanner] = useState<{ kind: 'success' | 'error'; message: string } | null>(null);
  const [expandedCity, setExpandedCity] = useState<string | null>(null);

  // نماذج الإضافة
  const [cityAr, setCityAr] = useState('');
  const [cityEn, setCityEn] = useState('');
  const [districtAr, setDistrictAr] = useState('');
  const [districtEn, setDistrictEn] = useState('');
  const [catAr, setCatAr] = useState('');
  const [catEn, setCatEn] = useState('');
  const [catIcon, setCatIcon] = useState('');
  const [catColor, setCatColor] = useState('#6366f1');

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [c, cats] = await Promise.all([listCities(), listCategories()]);
      setCities(c);
      setCategories(cats);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'حدث خطأ غير متوقع');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  async function expandCity(cityId: string) {
    if (expandedCity === cityId) {
      setExpandedCity(null);
      return;
    }
    setExpandedCity(cityId);
    if (!districts[cityId]) {
      try {
        const list = await listDistricts(cityId);
        setDistricts((prev) => ({ ...prev, [cityId]: list }));
      } catch (err) {
        setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر تحميل الأحياء' });
      }
    }
  }

  async function handleAddCity(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setBanner(null);
    try {
      const city = await createCity({ name_ar: cityAr.trim(), name_en: cityEn.trim() });
      setCities((prev) => [...prev, city]);
      setCityAr('');
      setCityEn('');
      setBanner({ kind: 'success', message: `أُضيفت مدينة «${city.name_ar}» بنجاح.` });
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّرت إضافة المدينة' });
    } finally {
      setBusy(false);
    }
  }

  async function handleAddDistrict(e: FormEvent, cityId: string) {
    e.preventDefault();
    if (!expandedCity) return;
    setBusy(true);
    setBanner(null);
    try {
      const d = await createDistrict(cityId, { name_ar: districtAr.trim(), name_en: districtEn.trim() });
      setDistricts((prev) => ({ ...prev, [cityId]: [...(prev[cityId] ?? []), d] }));
      setDistrictAr('');
      setDistrictEn('');
      setBanner({ kind: 'success', message: `أُضيف حي «${d.name_ar}» بنجاح.` });
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّرت إضافة الحي' });
    } finally {
      setBusy(false);
    }
  }

  async function handleAddCategory(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setBanner(null);
    try {
      const cat = await createCategory({
        name_ar: catAr.trim(),
        name_en: catEn.trim(),
        icon_name: catIcon.trim() || undefined,
        color_hex: catColor,
        sort_order: categories.length + 1,
      });
      setCategories((prev) => [...prev, cat]);
      setCatAr('');
      setCatEn('');
      setCatIcon('');
      setBanner({ kind: 'success', message: `أُضيف تصنيف «${cat.name_ar}» بنجاح.` });
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّرت إضافة التصنيف' });
    } finally {
      setBusy(false);
    }
  }

  async function handleToggleCategory(cat: Category) {
    try {
      const updated = await toggleCategory(cat.id, !cat.is_active);
      setCategories((prev) => prev.map((c) => (c.id === cat.id ? updated : c)));
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر تحديث التصنيف' });
    }
  }

  async function handleDeleteCategory(cat: Category) {
    if (!window.confirm(`حذف تصنيف «${cat.name_ar}» نهائياً؟ لا يمكن التراجع عن هذا الإجراء.`)) return;
    try {
      await deleteCategory(cat.id);
      setCategories((prev) => prev.filter((c) => c.id !== cat.id));
      setBanner({ kind: 'success', message: `حُذف تصنيف «${cat.name_ar}».` });
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر حذف التصنيف' });
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          المدن والأحياء والتصنيفات
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          إدارة التغطية الجغرافية للمنصة وتصنيفات العروض — تظهر التغييرات فوراً في التطبيق والخريطة.
        </p>
      </div>

      {banner && (
        <ActionBanner kind={banner.kind} message={banner.message} onClose={() => setBanner(null)} />
      )}

      <div className="flex flex-wrap items-center gap-2" role="tablist" aria-label="أقسام التصنيف الجغرافي">
        <TabButton active={tab === 'cities'} onClick={() => setTab('cities')}>
          المدن والأحياء ({cities.length})
        </TabButton>
        <TabButton active={tab === 'categories'} onClick={() => setTab('categories')}>
          التصنيفات ({categories.length})
        </TabButton>
      </div>

      {loading ? (
        <LoadingState label="جارٍ تحميل البيانات الجغرافية…" />
      ) : error ? (
        <ErrorState message={error} onRetry={() => void load()} />
      ) : tab === 'cities' ? (
        <div className="grid gap-6 lg:grid-cols-5">
          <div className="lg:col-span-3">
            <DataTable
              columns={[
                {
                  key: 'name',
                  header: 'المدينة',
                  render: (c) => (
                    <div>
                      <p className="font-black text-ink-900">{c.name_ar}</p>
                      <p className="text-xs text-ink-400" dir="ltr">{c.name_en}</p>
                    </div>
                  ),
                },
                {
                  key: 'districts',
                  header: 'الأحياء',
                  render: (c) => `${(districts[c.id] ?? []).length || c.districts_count || 0} حي`,
                },
                {
                  key: 'active',
                  header: 'الحالة',
                  render: (c) => (
                    <span className={`chip ring-1 ring-inset ${c.is_active ? 'bg-emerald-50 text-emerald-700 ring-emerald-200' : 'bg-ink-100 text-ink-500 ring-ink-200'}`}>
                      {c.is_active ? 'مفعّلة' : 'معطّلة'}
                    </span>
                  ),
                },
                {
                  key: 'actions',
                  header: 'الأحياء',
                  render: (c) => (
                    <button
                      type="button"
                      className="btn-ghost !px-3.5 !py-2"
                      onClick={() => void expandCity(c.id)}
                      aria-expanded={expandedCity === c.id}
                    >
                      {expandedCity === c.id ? 'إخفاء الأحياء ↑' : 'عرض الأحياء ↓'}
                    </button>
                  ),
                },
              ]}
              rows={cities}
              rowKey={(c) => c.id}
              emptyTitle="لا توجد مدن بعد"
              emptyHint="أضف أول مدينة من النموذج المجاور ليبدأ التطبيق بتغطيتها."
            />

            {expandedCity && (
              <div className="card mt-4 animate-fade-up p-5">
                <h3 className="mb-3 font-black text-ink-900">
                  أحياء {cities.find((c) => c.id === expandedCity)?.name_ar}
                </h3>
                <div className="mb-4 flex flex-wrap gap-2">
                  {(districts[expandedCity] ?? []).length === 0 ? (
                    <p className="text-sm text-ink-500">لا توجد أحياء مسجلة لهذه المدينة بعد.</p>
                  ) : (
                    (districts[expandedCity] ?? []).map((d) => (
                      <span key={d.id} className="chip bg-brand-50 text-brand-700 ring-1 ring-inset ring-brand-100">
                        {d.name_ar} <span className="text-brand-400" dir="ltr">· {d.name_en}</span>
                      </span>
                    ))
                  )}
                </div>
                <form onSubmit={(e) => void handleAddDistrict(e, expandedCity)} className="flex flex-wrap items-end gap-3">
                  <div className="min-w-40 flex-1">
                    <label className="label" htmlFor="district-ar">اسم الحي (عربي)</label>
                    <input id="district-ar" className="input" value={districtAr} onChange={(e) => setDistrictAr(e.target.value)} required placeholder="مثال: حي الياسمين" />
                  </div>
                  <div className="min-w-40 flex-1">
                    <label className="label" htmlFor="district-en">اسم الحي (إنجليزي)</label>
                    <input id="district-en" className="input" dir="ltr" value={districtEn} onChange={(e) => setDistrictEn(e.target.value)} required placeholder="Al Yasmin" />
                  </div>
                  <button type="submit" className="btn-primary" disabled={busy}>إضافة الحي +</button>
                </form>
              </div>
            )}
          </div>

          <div className="lg:col-span-2">
            <form onSubmit={(e) => void handleAddCity(e)} className="card space-y-4 p-5">
              <h3 className="font-black text-ink-900">إضافة مدينة جديدة</h3>
              <div>
                <label className="label" htmlFor="city-ar">اسم المدينة (عربي)</label>
                <input id="city-ar" className="input" value={cityAr} onChange={(e) => setCityAr(e.target.value)} required placeholder="مثال: الرياض" />
              </div>
              <div>
                <label className="label" htmlFor="city-en">اسم المدينة (إنجليزي)</label>
                <input id="city-en" className="input" dir="ltr" value={cityEn} onChange={(e) => setCityEn(e.target.value)} required placeholder="Riyadh" />
              </div>
              <button type="submit" className="btn-primary w-full" disabled={busy}>
                {busy ? 'جارٍ الإضافة…' : 'إضافة المدينة +'}
              </button>
              <p className="text-xs leading-relaxed text-ink-400">
                تُضاف المدينة بلا إحداثيات أولاً؛ تُضبط نقطة المركز والحدود من خادم قاعدة البيانات (PostGIS) عند الحاجة للبحث المكاني الدقيق.
              </p>
            </form>
          </div>
        </div>
      ) : (
        <div className="grid gap-6 lg:grid-cols-5">
          <div className="lg:col-span-3">
            <DataTable
              columns={[
                {
                  key: 'name',
                  header: 'التصنيف',
                  render: (c) => (
                    <div className="flex items-center gap-3">
                      <span
                        className="flex h-10 w-10 items-center justify-center rounded-xl text-lg text-white"
                        style={{ backgroundColor: c.color_hex ?? '#6366f1' }}
                        aria-hidden
                      >
                        {c.icon_name ?? '◈'}
                      </span>
                      <div>
                        <p className="font-black text-ink-900">{c.name_ar}</p>
                        <p className="text-xs text-ink-400" dir="ltr">{c.name_en}</p>
                      </div>
                    </div>
                  ),
                },
                {
                  key: 'order',
                  header: 'الترتيب',
                  render: (c) => c.sort_order,
                },
                {
                  key: 'deals',
                  header: 'العروض',
                  render: (c) => (c.deals_count ?? 0).toLocaleString('ar-SA'),
                },
                {
                  key: 'active',
                  header: 'الحالة',
                  render: (c) => (
                    <button
                      type="button"
                      onClick={() => void handleToggleCategory(c)}
                      className={`chip cursor-pointer ring-1 ring-inset transition ${
                        c.is_active
                          ? 'bg-emerald-50 text-emerald-700 ring-emerald-200'
                          : 'bg-ink-100 text-ink-500 ring-ink-200'
                      }`}
                      title="انقر لتبديل التفعيل"
                    >
                      {c.is_active ? 'مفعّل' : 'معطّل'}
                    </button>
                  ),
                },
                {
                  key: 'actions',
                  header: 'الإجراء',
                  render: (c) => (
                    <button type="button" className="btn-danger !px-3.5 !py-2" onClick={() => void handleDeleteCategory(c)}>
                      حذف
                    </button>
                  ),
                },
              ]}
              rows={[...categories].sort((a, b) => a.sort_order - b.sort_order)}
              rowKey={(c) => c.id}
              emptyTitle="لا توجد تصنيفات"
              emptyHint="أضف أول تصنيف (مطاعم، إلكترونيات، عطور…) من النموذج المجاور."
            />
          </div>

          <div className="lg:col-span-2">
            <form onSubmit={(e) => void handleAddCategory(e)} className="card space-y-4 p-5">
              <h3 className="font-black text-ink-900">إضافة تصنيف جديد</h3>
              <div>
                <label className="label" htmlFor="cat-ar">اسم التصنيف (عربي)</label>
                <input id="cat-ar" className="input" value={catAr} onChange={(e) => setCatAr(e.target.value)} required placeholder="مثال: مطاعم وكافيهات" />
              </div>
              <div>
                <label className="label" htmlFor="cat-en">اسم التصنيف (إنجليزي)</label>
                <input id="cat-en" className="input" dir="ltr" value={catEn} onChange={(e) => setCatEn(e.target.value)} required placeholder="Restaurants & Cafes" />
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="label" htmlFor="cat-icon">الأيقونة (اسم)</label>
                  <input id="cat-icon" className="input" dir="ltr" value={catIcon} onChange={(e) => setCatIcon(e.target.value)} placeholder="restaurant" />
                </div>
                <div>
                  <label className="label" htmlFor="cat-color">اللون</label>
                  <input id="cat-color" type="color" className="input !h-11 !p-1" value={catColor} onChange={(e) => setCatColor(e.target.value)} />
                </div>
              </div>
              <button type="submit" className="btn-primary w-full" disabled={busy}>
                {busy ? 'جارٍ الإضافة…' : 'إضافة التصنيف +'}
              </button>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}

function TabButton({
  active,
  onClick,
  children,
}: {
  active: boolean;
  onClick: () => void;
  children: React.ReactNode;
}) {
  return (
    <button
      type="button"
      role="tab"
      aria-selected={active}
      onClick={onClick}
      className={`rounded-xl px-4 py-2.5 text-sm font-black transition ${
        active
          ? 'bg-ink-900 text-white shadow-pop'
          : 'border border-ink-200 bg-white text-ink-700 hover:bg-ink-50'
      }`}
    >
      {children}
    </button>
  );
}
