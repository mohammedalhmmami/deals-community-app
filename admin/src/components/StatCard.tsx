interface StatCardProps {
  title: string;
  value: string;
  hint?: string;
  icon: string;
  accent: 'brand' | 'emerald' | 'amber' | 'rose' | 'sky';
  loading?: boolean;
  href?: string;
}

const ACCENTS: Record<StatCardProps['accent'], string> = {
  brand: 'from-brand-500 to-brand-700',
  emerald: 'from-emerald-500 to-emerald-700',
  amber: 'from-amber-500 to-amber-600',
  rose: 'from-rose-500 to-rose-700',
  sky: 'from-sky-500 to-sky-700',
};

export default function StatCard({
  title,
  value,
  hint,
  icon,
  accent,
  loading,
}: StatCardProps) {
  return (
    <div className="card animate-fade-up p-5">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <p className="text-sm font-bold text-ink-500">{title}</p>
          {loading ? (
            <div className="mt-2 h-9 w-24 animate-pulse rounded-lg bg-ink-100" />
          ) : (
            <p className="mt-1 truncate text-3xl font-black tracking-tight text-ink-900">
              {value}
            </p>
          )}
          {hint && !loading && (
            <p className="mt-1.5 text-xs font-semibold text-ink-400">{hint}</p>
          )}
        </div>
        <div
          className={`flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-gradient-to-br text-xl text-white shadow-pop ${ACCENTS[accent]}`}
          aria-hidden
        >
          {icon}
        </div>
      </div>
    </div>
  );
}
