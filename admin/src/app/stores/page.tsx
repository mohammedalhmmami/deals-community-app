'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ApiError,
  formatDateTime,
  getAdminQueue,
  verifyStore,
  type Store,
} from '@/lib/api';
import DataTable from '@/components/DataTable';
import StatusBadge from '@/components/StatusBadge';
import { ActionBanner, ErrorState, LoadingState, SearchInput } from '@/components/States';

const ALL_BADGES = [
  { id: 'verified', label: 'موثّق ✓' },
  { id: 'top_rated', label: 'الأعلى تقييماً' },
  { id: 'fast_updating', label: 'سريع التحديث' },
] as const;

const PAGE_SIZE = 10;

export default function StoresPage() {
  const [stores, setStores] = useState<Store[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<'pending' | 'all'>('pending');
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [banner, setBanner] = useState<{ kind: 'success' | 'error'; message: string } | null>(null);
  const [badgeDraft, setBadgeDraft] = useState<Record<string, string[]>>({});

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const queue = await getAdminQueue();
      setStores(queue.stores);
      const drafts: Record<string, string[]> = {};
      queue.stores.forEach((s) => {
        drafts[s.id] = s.badges ?? [];
      });
      setBadgeDraft(drafts);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'حدث خطأ غير متوقع');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  useEffect(() => {
    setPage(1);
  }, [search, filter]);

  const filtered = useMemo(() => {
    const q = search.trim();
    return stores.filter((s) => {
      if (filter === 'pending' && s.verification_status !== 'pending') return false;
      if (!q) return true;
      return (
        s.name_ar.includes(q) ||
        (s.name_en ?? '').toLowerCase().includes(q.toLowerCase()) ||
        s.slug.toLowerCase().includes(q.toLowerCase())
      );
    });
  }, [stores, search, filter]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const pageRows = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  async function decide(store: Store, status: 'verified' | 'rejected') {
    setBusyId(store.id);
    setBanner(null);
    try {
      await verifyStore(store.id, {
        verification_status: status,
        badges: badgeDraft[store.id] ?? [],
      });
      setBanner({
        kind: 'success',
        message:
          status === 'verified'
            ? `تم توثيق المتجر «${store.name_ar}» بنجاح وظهر للمتسوقين.`
            : `تم رفض توثيق المتجر «${store.name_ar}» وسيُبلَّغ مالكه بالقرار.`,
      });
      await load();
    } catch (err) {
      setBanner({
        kind: 'error',
        message: err instanceof ApiError ? err.message : 'تعذّر تنفيذ القرار',
      });
    } finally {
      setBusyId(null);
    }
  }

  function toggleBadge(storeId: string, badge: string) {
    setBadgeDraft((prev) => {
      const current = prev[storeId] ?? [];
      return {
        ...prev,
        [storeId]: current.includes(badge)
          ? current.filter((b) => b !== badge)
          : [...current, badge],
      };
    });
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          توثيق المتاجر
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          طابور اعتماد التجار: راجع بيانات المتجر ووثائقه، ثم اعتمد أو ارفض،
          وعيّن الشارات قبل الاعتماد.
        </p>
      </div>

      {banner && (
        <ActionBanner kind={banner.kind} message={banner.message} onClose={() => setBanner(null)} />
      )}

      {loading ? (
        <LoadingState label="جارٍ تحميل طابور التوثيق…" />
      ) : error ? (
        <ErrorState message={error} onRetry={() => void load()} />
      ) : (
        <>
          <div className="flex flex-wrap items-center gap-3">
            <SearchInput
              value={search}
              onChange={setSearch}
              placeholder="ابحث باسم المتجر أو الـ slug…"
            />
            <div className="flex rounded-xl border border-ink-200 bg-white p-1" role="tablist" aria-label="تصفية المتاجر">
              <FilterTab active={filter === 'pending'} onClick={() => setFilter('pending')}>
                بانتظار التوثيق ({stores.filter((s) => s.verification_status === 'pending').length})
              </FilterTab>
              <FilterTab active={filter === 'all'} onClick={() => setFilter('all')}>
                الكل ({stores.length})
              </FilterTab>
            </div>
          </div>

          <DataTable
            columns={[
              {
                key: 'name',
                header: 'المتجر',
                render: (s) => (
                  <div className="flex items-center gap-3">
                    {s.logo_url ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img src={s.logo_url} alt={`شعار ${s.name_ar}`} className="h-10 w-10 rounded-xl object-cover ring-1 ring-ink-100" />
                    ) : (
                      <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-brand-50 text-lg font-black text-brand-700">
                        {s.name_ar.charAt(0)}
                      </span>
                    )}
                    <div className="min-w-0">
                      <p className="font-black text-ink-900">{s.name_ar}</p>
                      <p className="truncate text-xs text-ink-400">
                        {s.name_en ?? ''} · <span dir="ltr">@{s.slug}</span>
                      </p>
                    </div>
                  </div>
                ),
              },
              {
                key: 'owner',
                header: 'المالك',
                render: (s) => (
                  <div>
                    <p className="font-bold">{s.owner_name ?? '—'}</p>
                    <p className="text-xs text-ink-400" dir="ltr">{s.owner_phone ?? ''}</p>
                  </div>
                ),
              },
              {
                key: 'contacts',
                header: 'التواصل',
                render: (s) => (
                  <div className="space-y-0.5 text-xs">
                    {s.whatsapp_number && <p dir="ltr">واتساب: {s.whatsapp_number}</p>}
                    {s.instagram_handle && <p dir="ltr">إنستغرام: {s.instagram_handle}</p>}
                    {s.website_url && <p className="truncate max-w-[180px]" dir="ltr">{s.website_url}</p>}
                    {!s.whatsapp_number && !s.instagram_handle && !s.website_url && '—'}
                  </div>
                ),
              },
              {
                key: 'score',
                header: 'المصداقية',
                render: (s) => (
                  <span className="font-black text-ink-900">{s.credibility_score.toFixed(2)}</span>
                ),
              },
              {
                key: 'badges',
                header: 'الشارات',
                render: (s) => (
                  <div className="flex flex-wrap gap-1.5">
                    {ALL_BADGES.map((b) => {
                      const on = (badgeDraft[s.id] ?? []).includes(b.id);
                      return (
                        <button
                          key={b.id}
                          type="button"
                          onClick={() => toggleBadge(s.id, b.id)}
                          disabled={s.verification_status !== 'pending' || busyId === s.id}
                          aria-pressed={on}
                          title="انقر لتبديل الشارة قبل الاعتماد"
                          className={`chip cursor-pointer ring-1 ring-inset transition ${
                            on
                              ? 'bg-brand-600 text-white ring-brand-600'
                              : 'bg-ink-50 text-ink-500 ring-ink-200 hover:bg-ink-100'
                          } disabled:cursor-not-allowed disabled:opacity-60`}
                        >
                          {b.label}
                        </button>
                      );
                    })}
                  </div>
                ),
              },
              {
                key: 'created',
                header: 'تاريخ الطلب',
                render: (s) => formatDateTime(s.created_at),
              },
              {
                key: 'status',
                header: 'الحالة',
                render: (s) => <StatusBadge status={s.verification_status} />,
              },
              {
                key: 'actions',
                header: 'الإجراء',
                render: (s) =>
                  s.verification_status === 'pending' ? (
                    <div className="flex gap-2">
                      <button
                        type="button"
                        className="btn-success"
                        disabled={busyId === s.id}
                        onClick={() => void decide(s, 'verified')}
                      >
                        {busyId === s.id ? '…' : 'اعتماد ✓'}
                      </button>
                      <button
                        type="button"
                        className="btn-danger !px-3.5 !py-2"
                        disabled={busyId === s.id}
                        onClick={() => void decide(s, 'rejected')}
                      >
                        رفض
                      </button>
                    </div>
                  ) : (
                    <span className="text-xs font-bold text-ink-400">تم البتّ فيه</span>
                  ),
              },
            ]}
            rows={pageRows}
            rowKey={(s) => s.id}
            page={page}
            totalPages={totalPages}
            total={filtered.length}
            onPageChange={setPage}
            emptyTitle="لا توجد متاجر مطابقة"
            emptyHint={
              filter === 'pending'
                ? 'لا توجد طلبات توثيق معلّقة حالياً — ستظهر الطلبات الجديدة هنا فور تسجيل أي متجر.'
                : 'لا توجد متاجر مطابقة لبحثك — جرّب كلمة أخرى أو امسح البحث.'
            }
          />
        </>
      )}
    </div>
  );
}

function FilterTab({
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
      className={`rounded-lg px-3.5 py-2 text-sm font-bold transition ${
        active ? 'bg-ink-900 text-white shadow-sm' : 'text-ink-600 hover:bg-ink-50'
      }`}
    >
      {children}
    </button>
  );
}
