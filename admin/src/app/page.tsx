'use client';

import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import {
  ApiError,
  formatDateTime,
  formatNumber,
  getAdminQueue,
  getAdminStats,
  type AdminQueue,
  type AdminStats,
} from '@/lib/api';
import StatCard from '@/components/StatCard';
import DataTable from '@/components/DataTable';
import StatusBadge from '@/components/StatusBadge';
import { ErrorState, LoadingState } from '@/components/States';

export default function DashboardPage() {
  const [stats, setStats] = useState<AdminStats | null>(null);
  const [queue, setQueue] = useState<AdminQueue | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [s, q] = await Promise.all([getAdminStats(), getAdminQueue()]);
      setStats(s);
      setQueue(q);
    } catch (err) {
      setError(
        err instanceof ApiError
          ? err.message
          : 'حدث خطأ غير متوقع أثناء تحميل لوحة التحكم',
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  if (loading) {
    return (
      <div className="space-y-6">
        <PageHeader />
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <StatCard key={i} title="…" value="—" icon="…" accent="brand" loading />
          ))}
        </div>
        <LoadingState label="جارٍ تحميل مؤشرات المنصة…" />
      </div>
    );
  }

  if (error || !stats) {
    return (
      <div className="space-y-6">
        <PageHeader />
        <ErrorState message={error ?? 'لا تتوفر بيانات'} onRetry={() => void load()} />
      </div>
    );
  }

  const pendingStores = (queue?.stores ?? []).filter(
    (s) => s.verification_status === 'pending',
  );
  const openReports = (queue?.reports ?? []).filter((r) => r.status === 'open');

  return (
    <div className="space-y-6">
      <PageHeader onRefresh={() => void load()} />

      {/* بطاقات KPI */}
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <StatCard
          title="عروض نشطة"
          value={formatNumber(stats.active_deals)}
          hint={`${formatNumber(stats.pending_deals)} بانتظار المراجعة`}
          icon="🎟️"
          accent="brand"
        />
        <StatCard
          title="متاجر مسجلة"
          value={formatNumber(stats.total_stores)}
          hint={`${formatNumber(stats.pending_stores)} بانتظار التوثيق`}
          icon="🏬"
          accent="emerald"
        />
        <StatCard
          title="مستخدمون"
          value={formatNumber(stats.total_users)}
          hint="متسوقون + تجار + مدراء"
          icon="👥"
          accent="sky"
        />
        <StatCard
          title="بلاغات مفتوحة"
          value={formatNumber(stats.open_reports)}
          hint="تحتاج مراجعة بشرية"
          icon="🚩"
          accent="rose"
        />
      </div>

      {/* مؤشرات تفاعل ثانوية */}
      <div className="grid gap-4 sm:grid-cols-3">
        <MiniMetric label="إجمالي مشاهدات العروض" value={formatNumber(stats.total_views)} />
        <MiniMetric label="مرات نسخ الأكواد" value={formatNumber(stats.total_code_copies)} />
        <MiniMetric
          label="عروض بانتظار المراجعة"
          value={formatNumber(stats.pending_deals)}
          action={{ href: '/deals', label: 'فتح طابور الإشراف ←' }}
        />
      </div>

      {/* متاجر بانتظار التوثيق */}
      <section>
        <SectionHead
          title="متاجر بانتظار التوثيق"
          href="/stores"
          linkLabel="عرض كل الطلبات ←"
        />
        <DataTable
          columns={[
            {
              key: 'name',
              header: 'المتجر',
              render: (s) => (
                <div className="flex items-center gap-3">
                  <span className="flex h-10 w-10 items-center justify-center rounded-xl bg-brand-50 text-lg font-black text-brand-700">
                    {s.name_ar.charAt(0)}
                  </span>
                  <div>
                    <p className="font-black text-ink-900">{s.name_ar}</p>
                    <p className="text-xs text-ink-400" dir="ltr">@{s.slug}</p>
                  </div>
                </div>
              ),
            },
            {
              key: 'category',
              header: 'التصنيف',
              render: (s) => s.category_name_ar ?? '—',
            },
            {
              key: 'score',
              header: 'المصداقية',
              render: (s) => `${s.credibility_score.toFixed(2)} / 5`,
            },
            {
              key: 'created',
              header: 'تاريخ التسجيل',
              render: (s) => formatDateTime(s.created_at),
            },
            {
              key: 'status',
              header: 'الحالة',
              render: (s) => <StatusBadge status={s.verification_status} />,
            },
          ]}
          rows={pendingStores.slice(0, 5)}
          rowKey={(s) => s.id}
          emptyTitle="لا توجد طلبات توثيق معلّقة"
          emptyHint="كل المتاجر المسجلة موثّقة أو مرفوضة حالياً — ستظهر الطلبات الجديدة هنا فور وصولها."
          emptyAction={
            <Link href="/stores" className="btn-ghost">فتح طابور التوثيق</Link>
          }
        />
      </section>

      {/* بلاغات مفتوحة */}
      <section>
        <SectionHead
          title="أحدث البلاغات المفتوحة"
          href="/deals"
          linkLabel="فتح مركز البلاغات ←"
        />
        <DataTable
          columns={[
            {
              key: 'target',
              header: 'الهدف',
              render: (r) => (
                <div>
                  <p className="font-bold text-ink-900">{r.target_title ?? r.target_id}</p>
                  <p className="text-xs text-ink-400">
                    {r.target_type === 'deal' ? 'عرض' : r.target_type === 'store' ? 'متجر' : 'تعليق'}
                  </p>
                </div>
              ),
            },
            {
              key: 'reason',
              header: 'السبب',
              render: (r) => (
                <span className="chip bg-rose-50 text-rose-700 ring-1 ring-inset ring-rose-200">
                  {reasonLabel(r.reason)}
                </span>
              ),
            },
            {
              key: 'notes',
              header: 'ملاحظات المُبلِّغ',
              render: (r) => (
                <span className="block max-w-xs truncate text-ink-600" title={r.notes ?? ''}>
                  {r.notes ?? '—'}
                </span>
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
          ]}
          rows={openReports.slice(0, 5)}
          rowKey={(r) => r.id}
          emptyTitle="لا توجد بلاغات مفتوحة"
          emptyHint="لم يبلّغ المستخدمون عن أي محتوى مخالف — ستظهر البلاغات الجديدة هنا فور وصولها."
        />
      </section>
    </div>
  );
}

function reasonLabel(reason: string): string {
  const map: Record<string, string> = {
    expired: 'عرض منتهي',
    fake_discount: 'خصم وهمي',
    spam: 'إزعاج / سبام',
    inappropriate: 'محتوى غير لائق',
    wrong_location: 'موقع خاطئ',
  };
  return map[reason] ?? reason;
}

function PageHeader({ onRefresh }: { onRefresh?: () => void }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-3">
      <div>
        <h1 className="text-2xl font-black tracking-tight text-ink-900 sm:text-3xl">
          لوحة التحكم
        </h1>
        <p className="mt-1 text-sm text-ink-500">
          نظرة شاملة على صحة المنصة — تُحدَّث من الـ API مباشرة عند كل تحميل.
        </p>
      </div>
      {onRefresh && (
        <button type="button" onClick={onRefresh} className="btn-ghost">
          تحديث البيانات ↻
        </button>
      )}
    </div>
  );
}

function SectionHead({
  title,
  href,
  linkLabel,
}: {
  title: string;
  href: string;
  linkLabel: string;
}) {
  return (
    <div className="mb-3 flex items-center justify-between gap-3">
      <h2 className="text-lg font-black text-ink-900">{title}</h2>
      <Link href={href} className="text-sm font-bold text-brand-600 hover:text-brand-700">
        {linkLabel}
      </Link>
    </div>
  );
}

function MiniMetric({
  label,
  value,
  action,
}: {
  label: string;
  value: string;
  action?: { href: string; label: string };
}) {
  return (
    <div className="card flex items-center justify-between gap-3 px-5 py-4">
      <div>
        <p className="text-xs font-bold text-ink-500">{label}</p>
        <p className="mt-0.5 text-xl font-black text-ink-900">{value}</p>
      </div>
      {action && (
        <Link href={action.href} className="shrink-0 text-xs font-bold text-brand-600 hover:text-brand-700">
          {action.label}
        </Link>
      )}
    </div>
  );
}
