import type { ReactNode } from 'react';

export type StatusKind =
  | 'pending'
  | 'verified'
  | 'rejected'
  | 'active'
  | 'paused'
  | 'expired'
  | 'draft'
  | 'pending_review'
  | 'open'
  | 'resolved'
  | 'dismissed'
  | 'featured'
  | 'info';

const MAP: Record<StatusKind, { label: string; classes: string }> = {
  pending: { label: 'قيد الانتظار', classes: 'bg-amber-50 text-amber-700 ring-amber-200' },
  pending_review: { label: 'بانتظار المراجعة', classes: 'bg-amber-50 text-amber-700 ring-amber-200' },
  verified: { label: 'موثّق', classes: 'bg-emerald-50 text-emerald-700 ring-emerald-200' },
  active: { label: 'نشط', classes: 'bg-emerald-50 text-emerald-700 ring-emerald-200' },
  rejected: { label: 'مرفوض', classes: 'bg-red-50 text-red-700 ring-red-200' },
  paused: { label: 'متوقف مؤقتاً', classes: 'bg-ink-100 text-ink-600 ring-ink-200' },
  expired: { label: 'منتهي', classes: 'bg-ink-100 text-ink-500 ring-ink-200' },
  draft: { label: 'مسودة', classes: 'bg-ink-100 text-ink-600 ring-ink-200' },
  open: { label: 'مفتوح', classes: 'bg-red-50 text-red-700 ring-red-200' },
  resolved: { label: 'تمت المعالجة', classes: 'bg-emerald-50 text-emerald-700 ring-emerald-200' },
  dismissed: { label: 'مرفوض (بلاغ)', classes: 'bg-ink-100 text-ink-600 ring-ink-200' },
  featured: { label: 'مميز', classes: 'bg-brand-50 text-brand-700 ring-brand-200' },
  info: { label: 'معلومة', classes: 'bg-sky-50 text-sky-700 ring-sky-200' },
};

interface StatusBadgeProps {
  status: string;
  label?: string;
}

/** شارة حالة عربية موحّدة لكل الجداول. القيم غير المعروفة تُعرض كما هي بلون محايد. */
export default function StatusBadge({ status, label }: StatusBadgeProps) {
  const entry = MAP[status as StatusKind];
  return (
    <span
      className={`chip ring-1 ring-inset ${
        entry ? entry.classes : 'bg-ink-100 text-ink-600 ring-ink-200'
      }`}
    >
      <span className="h-1.5 w-1.5 rounded-full bg-current" aria-hidden />
      {label ?? entry?.label ?? status}
    </span>
  );
}

export function ReportReasonBadge({ reason }: { reason: string }) {
  const labels: Record<string, string> = {
    expired: 'عرض منتهي',
    fake_discount: 'خصم وهمي',
    spam: 'إزعاج / سبام',
    inappropriate: 'محتوى غير لائق',
    wrong_location: 'موقع خاطئ',
  };
  return (
    <span className="chip bg-rose-50 text-rose-700 ring-1 ring-inset ring-rose-200">
      {labels[reason] ?? reason}
    </span>
  );
}

export function IconBadge({ children }: { children: ReactNode }) {
  return (
    <span className="inline-flex h-9 w-9 items-center justify-center rounded-xl bg-brand-50 text-base text-brand-700 ring-1 ring-inset ring-brand-100">
      {children}
    </span>
  );
}
