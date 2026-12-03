'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ApiError,
  formatDateTime,
  formatNumber,
  formatSar,
  listAffiliates,
  type Affiliate,
} from '@/lib/api';
import DataTable from '@/components/DataTable';
import StatCard from '@/components/StatCard';
import { ErrorState, LoadingState, SearchInput } from '@/components/States';

const PAGE_SIZE = 10;

export default function AffiliatesPage() {
  const [affiliates, setAffiliates] = useState<Affiliate[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      setAffiliates(await listAffiliates());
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
  }, [search]);

  const filtered = useMemo(() => {
    const q = search.trim();
    if (!q) return affiliates;
    return affiliates.filter(
      (a) =>
        (a.user_name ?? '').includes(q) ||
        (a.user_phone ?? '').includes(q) ||
        a.referral_code.toLowerCase().includes(q.toLowerCase()),
    );
  }, [affiliates, search]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const pageRows = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  const totals = useMemo(
    () => ({
      marketers: affiliates.length,
      stores: affiliates.reduce((a, x) => a + x.total_stores_referred, 0),
      earnings: affiliates.reduce((a, x) => a + Number(x.total_earnings_sar || 0), 0),
    }),
    [affiliates],
  );

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          المسوّقون والعمولات
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          تتبّع المسوّقين بالعمولة: من جلب متاجر جديدة للمنصة، ونسبة عمولته،
          وإجمالي مستحقاته — تُحتسب الأرباح من المتاجر المُحالة الموثّقة فقط.
        </p>
      </div>

      {loading ? (
        <LoadingState label="جارٍ تحميل بيانات المسوّقين…" />
      ) : error ? (
        <ErrorState message={error} onRetry={() => void load()} />
      ) : (
        <>
          <div className="grid gap-4 sm:grid-cols-3">
            <StatCard title="مسوّق نشط" value={formatNumber(totals.marketers)} icon="🤝" accent="brand" />
            <StatCard title="متاجر مُحالة وموثّقة" value={formatNumber(totals.stores)} icon="🏬" accent="emerald" />
            <StatCard title="إجمالي العمولات المستحقة" value={formatSar(totals.earnings)} icon="💰" accent="amber" />
          </div>

          <div className="flex flex-wrap items-center gap-3">
            <SearchInput
              value={search}
              onChange={setSearch}
              placeholder="ابحث بالاسم أو الجوال أو كود الإحالة…"
            />
          </div>

          <DataTable
            columns={[
              {
                key: 'user',
                header: 'المسوّق',
                render: (a) => (
                  <div className="flex items-center gap-3">
                    <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-amber-50 text-lg font-black text-amber-700">
                      {(a.user_name ?? '؟').charAt(0)}
                    </span>
                    <div>
                      <p className="font-black text-ink-900">{a.user_name ?? '—'}</p>
                      <p className="text-xs text-ink-400" dir="ltr">{a.user_phone ?? ''}</p>
                    </div>
                  </div>
                ),
              },
              {
                key: 'code',
                header: 'كود الإحالة',
                render: (a) => (
                  <code dir="ltr" className="rounded-lg bg-ink-100 px-2.5 py-1 text-xs font-black text-ink-800">
                    {a.referral_code}
                  </code>
                ),
              },
              {
                key: 'rate',
                header: 'نسبة العمولة',
                render: (a) => `${Number(a.commission_rate).toFixed(1)}%`,
              },
              {
                key: 'stores',
                header: 'متاجر مُحالة',
                render: (a) => formatNumber(a.total_stores_referred),
              },
              {
                key: 'earnings',
                header: 'الأرباح (ر.س)',
                render: (a) => (
                  <span className="font-black text-emerald-700">
                    {formatSar(Number(a.total_earnings_sar))}
                  </span>
                ),
              },
              {
                key: 'since',
                header: 'مسوّق منذ',
                render: (a) => formatDateTime(a.created_at),
              },
            ]}
            rows={pageRows}
            rowKey={(a) => a.id}
            page={page}
            totalPages={totalPages}
            total={filtered.length}
            onPageChange={setPage}
            emptyTitle="لا يوجد مسوّقون بعد"
            emptyHint="لم يسجّل أي مستخدم كمسوّق بالعمولة بعد — عندما يبدأ المستخدمون بدعوة المتاجر عبر أكواد الإحالة ستظهر بياناتهم هنا."
          />

          <p className="text-xs leading-relaxed text-ink-400">
            ملاحظة: تُحتسب العمولة على المتاجر المُحالة التي أكملت التوثيق فقط،
            وتُصرف المستحقات بعد مراجعة الإدارة — لا تُصرف أي عمولة تلقائياً من لوحة التحكم.
          </p>
        </>
      )}
    </div>
  );
}
