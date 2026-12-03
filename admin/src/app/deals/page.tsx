'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ApiError,
  formatDateTime,
  getAdminQueue,
  moderateDeal,
  resolveReport,
  timeLeft,
  type AdminQueue,
  type Deal,
  type Report,
} from '@/lib/api';
import DataTable from '@/components/DataTable';
import StatusBadge, { ReportReasonBadge } from '@/components/StatusBadge';
import { ActionBanner, ErrorState, LoadingState, SearchInput } from '@/components/States';

type Tab = 'deals' | 'reports';
const PAGE_SIZE = 10;

export default function DealsPage() {
  const [queue, setQueue] = useState<AdminQueue | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [tab, setTab] = useState<Tab>('deals');
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState<'all' | 'pending_review' | 'active' | 'rejected'>('all');
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [banner, setBanner] = useState<{ kind: 'success' | 'error'; message: string } | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      setQueue(await getAdminQueue());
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
  }, [search, statusFilter, tab]);

  const deals = useMemo(() => {
    const q = search.trim().toLowerCase();
    return (queue?.deals ?? []).filter((d) => {
      if (statusFilter !== 'all' && d.status !== statusFilter) return false;
      if (!q) return true;
      return (
        d.title_ar.includes(search.trim()) ||
        (d.store_name_ar ?? '').includes(search.trim()) ||
        (d.promo_code ?? '').toLowerCase().includes(q)
      );
    });
  }, [queue, search, statusFilter]);

  const reports = useMemo(() => {
    const q = search.trim();
    return (queue?.reports ?? []).filter((r) => {
      if (!q) return true;
      return (
        (r.target_title ?? '').includes(q) ||
        r.reason.includes(q) ||
        (r.notes ?? '').includes(q)
      );
    });
  }, [queue, search]);

  const dealPages = Math.max(1, Math.ceil(deals.length / PAGE_SIZE));
  const reportPages = Math.max(1, Math.ceil(reports.length / PAGE_SIZE));
  const dealRows = deals.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
  const reportRows = reports.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  async function decideDeal(deal: Deal, status: 'active' | 'rejected' | 'paused') {
    setBusyId(deal.id);
    setBanner(null);
    try {
      await moderateDeal(deal.id, status);
      setBanner({
        kind: 'success',
        message:
          status === 'active'
            ? `تم نشر العرض «${deal.title_ar}» وأصبح ظاهراً للمتسوقين.`
            : status === 'rejected'
              ? `تم رفض العرض «${deal.title_ar}».`
              : `تم إيقاف العرض «${deal.title_ar}» مؤقتاً.`,
      });
      await load();
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر تنفيذ القرار' });
    } finally {
      setBusyId(null);
    }
  }

  async function decideReport(report: Report, status: 'resolved' | 'dismissed') {
    setBusyId(report.id);
    setBanner(null);
    try {
      await resolveReport(report.id, status);
      setBanner({
        kind: 'success',
        message:
          status === 'resolved'
            ? 'تمت معالجة البلاغ وإغلاقه.'
            : 'تم رفض البلاغ وإغلاقه دون إجراء.',
      });
      await load();
    } catch (err) {
      setBanner({ kind: 'error', message: err instanceof ApiError ? err.message : 'تعذّر حل البلاغ' });
    } finally {
      setBusyId(null);
    }
  }

  const openReports = (queue?.reports ?? []).filter((r) => r.status === 'open').length;
  const pendingDeals = (queue?.deals ?? []).filter((d) => d.status === 'pending_review').length;

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          إشراف العروض والبلاغات
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          راجع العروض الواردة قبل نشرها، وعالج بلاغات المجتمع — كل قرار يُسجَّل ويظهر أثره فوراً في التطبيق.
        </p>
      </div>

      {banner && (
        <ActionBanner kind={banner.kind} message={banner.message} onClose={() => setBanner(null)} />
      )}

      {/* تبويبات */}
      <div className="flex flex-wrap items-center gap-2" role="tablist" aria-label="أقسام الإشراف">
        <TabButton active={tab === 'deals'} onClick={() => setTab('deals')}>
          العروض ({pendingDeals} بانتظار المراجعة)
        </TabButton>
        <TabButton active={tab === 'reports'} onClick={() => setTab('reports')}>
          البلاغات ({openReports} مفتوحة)
        </TabButton>
      </div>

      {loading ? (
        <LoadingState label="جارٍ تحميل طابور الإشراف…" />
      ) : error ? (
        <ErrorState message={error} onRetry={() => void load()} />
      ) : tab === 'deals' ? (
        <>
          <div className="flex flex-wrap items-center gap-3">
            <SearchInput value={search} onChange={setSearch} placeholder="ابحث بعنوان العرض أو المتجر أو الكود…" />
            <select
              className="input !w-auto"
              value={statusFilter}
              onChange={(e) => setStatusFilter(e.target.value as typeof statusFilter)}
              aria-label="تصفية حسب الحالة"
            >
              <option value="all">كل الحالات</option>
              <option value="pending_review">بانتظار المراجعة</option>
              <option value="active">نشط</option>
              <option value="rejected">مرفوض</option>
            </select>
          </div>
          <DataTable
            columns={[
              {
                key: 'deal',
                header: 'العرض',
                render: (d) => (
                  <div className="min-w-0 max-w-sm">
                    <p className="font-black text-ink-900">{d.title_ar}</p>
                    <p className="truncate text-xs text-ink-400">
                      {d.store_name_ar ?? '—'} · {d.category_name_ar ?? '—'}
                    </p>
                  </div>
                ),
              },
              {
                key: 'discount',
                header: 'الخصم',
                render: (d) => (
                  <span className="chip bg-red-50 text-red-700 ring-1 ring-inset ring-red-200">
                    خصم {d.discount_percentage}%
                  </span>
                ),
              },
              {
                key: 'votes',
                header: 'ثقة المجتمع',
                render: (d) => (
                  <span className="text-xs font-bold">
                    <span className="text-emerald-600">👍 {d.valid_votes_count}</span>
                    {' / '}
                    <span className="text-red-600">👎 {d.expired_votes_count}</span>
                  </span>
                ),
              },
              {
                key: 'views',
                header: 'المشاهدات',
                render: (d) => d.views_count.toLocaleString('ar-SA'),
              },
              {
                key: 'expires',
                header: 'الانتهاء',
                render: (d) => (
                  <span className={new Date(d.expires_at).getTime() - Date.now() < 86_400_000 ? 'font-bold text-amber-600' : ''}>
                    {timeLeft(d.expires_at)}
                  </span>
                ),
              },
              {
                key: 'status',
                header: 'الحالة',
                render: (d) => (
                  <span className="flex items-center gap-1.5">
                    <StatusBadge status={d.status} />
                    {d.is_featured && <StatusBadge status="featured" />}
                  </span>
                ),
              },
              {
                key: 'actions',
                header: 'الإجراء',
                render: (d) =>
                  d.status === 'pending_review' ? (
                    <div className="flex gap-2">
                      <button type="button" className="btn-success" disabled={busyId === d.id} onClick={() => void decideDeal(d, 'active')}>
                        نشر ✓
                      </button>
                      <button type="button" className="btn-danger !px-3.5 !py-2" disabled={busyId === d.id} onClick={() => void decideDeal(d, 'rejected')}>
                        رفض
                      </button>
                    </div>
                  ) : d.status === 'active' ? (
                    <button type="button" className="btn-ghost !px-3.5 !py-2" disabled={busyId === d.id} onClick={() => void decideDeal(d, 'paused')}>
                      إيقاف مؤقت
                    </button>
                  ) : (
                    <span className="text-xs font-bold text-ink-400">تم البتّ فيه</span>
                  ),
              },
            ]}
            rows={dealRows}
            rowKey={(d) => d.id}
            page={page}
            totalPages={dealPages}
            total={deals.length}
            onPageChange={setPage}
            emptyTitle="لا توجد عروض مطابقة"
            emptyHint="لا توجد عروض في طابور الإشراف مطابقة للفلاتر الحالية — ستظهر العروض الجديدة هنا فور إرسالها من التجار."
          />
        </>
      ) : (
        <>
          <div className="flex flex-wrap items-center gap-3">
            <SearchInput value={search} onChange={setSearch} placeholder="ابحث في البلاغات…" />
          </div>
          <DataTable
            columns={[
              {
                key: 'target',
                header: 'الهدف المُبلَّغ عنه',
                render: (r) => (
                  <div>
                    <p className="font-bold text-ink-900">{r.target_title ?? r.target_id}</p>
                    <p className="text-xs text-ink-400">
                      {r.target_type === 'deal' ? 'عرض' : r.target_type === 'store' ? 'متجر' : 'تعليق'} · المُبلِّغ: {r.reporter_name ?? 'مستخدم'}
                    </p>
                  </div>
                ),
              },
              {
                key: 'reason',
                header: 'السبب',
                render: (r) => <ReportReasonBadge reason={r.reason} />,
              },
              {
                key: 'notes',
                header: 'ملاحظات',
                render: (r) => (
                  <span className="block max-w-xs truncate" title={r.notes ?? ''}>{r.notes ?? '—'}</span>
                ),
              },
              {
                key: 'created',
                header: 'التاريخ',
                render: (r) => formatDateTime(r.created_at),
              },
              {
                key: 'status',
                header: 'الحالة',
                render: (r) => <StatusBadge status={r.status} />,
              },
              {
                key: 'actions',
                header: 'الإجراء',
                render: (r) =>
                  r.status === 'open' ? (
                    <div className="flex gap-2">
                      <button type="button" className="btn-success" disabled={busyId === r.id} onClick={() => void decideReport(r, 'resolved')}>
                        حلّ البلاغ ✓
                      </button>
                      <button type="button" className="btn-ghost !px-3.5 !py-2" disabled={busyId === r.id} onClick={() => void decideReport(r, 'dismissed')}>
                        رفض البلاغ
                      </button>
                    </div>
                  ) : (
                    <span className="text-xs font-bold text-ink-400">مغلق</span>
                  ),
              },
            ]}
            rows={reportRows}
            rowKey={(r) => r.id}
            page={page}
            totalPages={reportPages}
            total={reports.length}
            onPageChange={setPage}
            emptyTitle="لا توجد بلاغات"
            emptyHint="لم يبلّغ المستخدمون عن أي محتوى بعد — ستظهر البلاغات هنا فور وصولها مع سببها وملاحظات المُبلِّغ."
          />
        </>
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
