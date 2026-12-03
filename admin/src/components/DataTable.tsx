'use client';

import type { ReactNode } from 'react';

export interface Column<T> {
  key: string;
  header: string;
  className?: string;
  render: (row: T) => ReactNode;
}

interface DataTableProps<T> {
  columns: Column<T>[];
  rows: T[];
  rowKey: (row: T) => string;
  loading?: boolean;
  emptyTitle?: string;
  emptyHint?: string;
  emptyAction?: ReactNode;
  page?: number;
  totalPages?: number;
  total?: number;
  onPageChange?: (page: number) => void;
}

/**
 * جدول إداري موحّد: ترويسة ثابتة، صفوف بتبادل لوني،
 * حالات تحميل (هيكل عظمي) وفارغ وترقيم صفحات.
 */
export default function DataTable<T>({
  columns,
  rows,
  rowKey,
  loading,
  emptyTitle = 'لا توجد بيانات',
  emptyHint = 'لا توجد عناصر مطابقة للفلاتر الحالية.',
  emptyAction,
  page,
  totalPages,
  total,
  onPageChange,
}: DataTableProps<T>) {
  return (
    <div className="card overflow-hidden">
      <div className="overflow-x-auto">
        <table className="w-full min-w-[720px] border-collapse text-sm">
          <thead>
            <tr className="border-b border-ink-100 bg-ink-50/70 text-start">
              {columns.map((col) => (
                <th
                  key={col.key}
                  scope="col"
                  className={`px-4 py-3.5 text-start text-xs font-black uppercase tracking-wide text-ink-500 ${col.className ?? ''}`}
                >
                  {col.header}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {loading ? (
              Array.from({ length: 5 }).map((_, i) => (
                <tr key={`skeleton-${i}`} className="border-b border-ink-50">
                  {columns.map((col) => (
                    <td key={col.key} className="px-4 py-4">
                      <div className="h-4 w-3/4 animate-pulse rounded bg-ink-100" />
                    </td>
                  ))}
                </tr>
              ))
            ) : rows.length === 0 ? (
              <tr>
                <td colSpan={columns.length} className="px-4 py-14 text-center">
                  <div className="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-2xl bg-ink-100 text-2xl" aria-hidden>
                    ◇
                  </div>
                  <p className="text-base font-black text-ink-800">{emptyTitle}</p>
                  <p className="mx-auto mt-1 max-w-sm text-sm text-ink-500">{emptyHint}</p>
                  {emptyAction && <div className="mt-4">{emptyAction}</div>}
                </td>
              </tr>
            ) : (
              rows.map((row) => (
                <tr
                  key={rowKey(row)}
                  className="border-b border-ink-50 transition last:border-0 hover:bg-brand-50/40"
                >
                  {columns.map((col) => (
                    <td
                      key={col.key}
                      className={`px-4 py-3.5 align-middle text-ink-800 ${col.className ?? ''}`}
                    >
                      {col.render(row)}
                    </td>
                  ))}
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>

      {totalPages !== undefined && totalPages > 1 && onPageChange && page !== undefined && (
        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-ink-100 px-4 py-3">
          <p className="text-xs font-semibold text-ink-500">
            الصفحة {page} من {totalPages}
            {total !== undefined && ` — ${total.toLocaleString('ar-SA')} عنصر`}
          </p>
          <div className="flex items-center gap-2">
            <button
              type="button"
              className="btn-ghost !px-3 !py-1.5 !text-xs"
              disabled={page <= 1}
              onClick={() => onPageChange(page - 1)}
            >
              السابق ←
            </button>
            <span className="rounded-lg bg-ink-100 px-3 py-1.5 text-xs font-black text-ink-700">
              {page}
            </span>
            <button
              type="button"
              className="btn-ghost !px-3 !py-1.5 !text-xs"
              disabled={page >= totalPages}
              onClick={() => onPageChange(page + 1)}
            >
              التالي →
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
