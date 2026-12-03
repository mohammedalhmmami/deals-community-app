'use client';

import type { ReactNode } from 'react';

/** مؤشر تحميل كامل الصفحة بتصميم متسق. */
export function LoadingState({ label = 'جارٍ تحميل البيانات…' }: { label?: string }) {
  return (
    <div
      className="card flex flex-col items-center justify-center px-6 py-16 text-center"
      role="status"
      aria-live="polite"
    >
      <div className="mb-4 h-11 w-11 rounded-full border-4 border-brand-100 border-t-brand-600 animate-spin-slow" aria-hidden />
      <p className="text-base font-black text-ink-800">{label}</p>
      <p className="mt-1 text-sm text-ink-500">يتم جلب أحدث البيانات من الخادم</p>
    </div>
  );
}

/** حالة فارغة مستقلة (خارج الجدول) مع زر إجراء اختياري. */
export function EmptyState({
  title,
  hint,
  action,
}: {
  title: string;
  hint?: string;
  action?: ReactNode;
}) {
  return (
    <div className="card flex flex-col items-center px-6 py-16 text-center">
      <div className="mb-4 flex h-16 w-16 items-center justify-center rounded-3xl bg-brand-50 text-3xl" aria-hidden>
        ◇
      </div>
      <p className="text-lg font-black text-ink-900">{title}</p>
      {hint && <p className="mt-1.5 max-w-md text-sm leading-relaxed text-ink-500">{hint}</p>}
      {action && <div className="mt-5">{action}</div>}
    </div>
  );
}

/** حالة خطأ مع زر إعادة المحاولة — تعرض رسالة الخادم الحقيقية. */
export function ErrorState({
  message,
  onRetry,
}: {
  message: string;
  onRetry?: () => void;
}) {
  return (
    <div
      className="rounded-2xl border border-red-200 bg-red-50 px-6 py-10 text-center"
      role="alert"
    >
      <div className="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-2xl bg-red-100 text-2xl" aria-hidden>
        !
      </div>
      <p className="text-base font-black text-red-800">تعذّر تحميل البيانات</p>
      <p className="mx-auto mt-1.5 max-w-lg text-sm leading-relaxed text-red-700">
        {message}
      </p>
      {onRetry && (
        <button type="button" onClick={onRetry} className="btn-danger mt-5">
          إعادة المحاولة
        </button>
      )}
    </div>
  );
}

/** شريط تنبيه نجاح/خطأ بعد تنفيذ إجراء (اعتماد، رفض، نشر…). */
export function ActionBanner({
  kind,
  message,
  onClose,
}: {
  kind: 'success' | 'error';
  message: string;
  onClose?: () => void;
}) {
  return (
    <div
      role={kind === 'error' ? 'alert' : 'status'}
      className={`mb-5 flex items-start justify-between gap-3 rounded-2xl border px-4 py-3.5 text-sm font-bold ${
        kind === 'success'
          ? 'border-emerald-200 bg-emerald-50 text-emerald-800'
          : 'border-red-200 bg-red-50 text-red-800'
      }`}
    >
      <span className="leading-relaxed">{message}</span>
      {onClose && (
        <button
          type="button"
          onClick={onClose}
          aria-label="إغلاق التنبيه"
          className="shrink-0 rounded-lg px-2 py-0.5 text-lg leading-none opacity-70 transition hover:opacity-100"
        >
          ×
        </button>
      )}
    </div>
  );
}

/** حقل بحث موحّد فوق الجداول. */
export function SearchInput({
  value,
  onChange,
  placeholder,
}: {
  value: string;
  onChange: (value: string) => void;
  placeholder: string;
}) {
  return (
    <div className="relative w-full sm:w-80">
      <span className="pointer-events-none absolute inset-y-0 start-3.5 flex items-center text-ink-400" aria-hidden>
        ⌕
      </span>
      <input
        type="search"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        placeholder={placeholder}
        className="input !ps-10"
        aria-label={placeholder}
      />
    </div>
  );
}
