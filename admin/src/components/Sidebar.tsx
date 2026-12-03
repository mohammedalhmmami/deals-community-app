'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { clearToken } from '@/lib/api';

interface NavItem {
  href: string;
  label: string;
  icon: string;
  exact?: boolean;
}

const NAV: NavItem[] = [
  { href: '/', label: 'لوحة التحكم', icon: '▦', exact: true },
  { href: '/stores', label: 'توثيق المتاجر', icon: '🏬' },
  { href: '/deals', label: 'إشراف العروض والبلاغات', icon: '🎟️' },
  { href: '/cities', label: 'المدن والأحياء والتصنيفات', icon: '🗺️' },
  { href: '/seed', label: 'النشر المنسّق', icon: '✦' },
  { href: '/affiliates', label: 'المسوّقون والعمولات', icon: '🤝' },
];

export default function Sidebar() {
  const pathname = usePathname();
  const router = useRouter();

  function logout() {
    clearToken();
    router.push('/login');
  }

  return (
    <aside className="fixed inset-y-0 right-0 z-40 flex w-72 flex-col bg-ink-900 text-white">
      {/* الشعار */}
      <div className="flex items-center gap-3 border-b border-white/10 px-6 py-5">
        <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl bg-gradient-to-br from-brand-500 to-emerald-500 text-xl font-black shadow-pop">
          %
        </div>
        <div className="min-w-0">
          <p className="truncate text-base font-black leading-tight">
            مجتمع التخفيضات
          </p>
          <p className="text-xs text-ink-300">لوحة تحكم الإدارة</p>
        </div>
      </div>

      {/* التنقل */}
      <nav className="flex-1 space-y-1 overflow-y-auto px-4 py-5">
        <p className="px-2 pb-2 text-[11px] font-bold uppercase tracking-wider text-ink-400">
          القائمة الرئيسية
        </p>
        {NAV.map((item) => {
          const active = item.exact
            ? pathname === item.href
            : pathname === item.href || pathname.startsWith(item.href + '/');
          return (
            <Link
              key={item.href}
              href={item.href}
              aria-current={active ? 'page' : undefined}
              className={`flex items-center gap-3 rounded-xl px-3.5 py-3 text-sm font-bold transition ${
                active
                  ? 'bg-brand-600 text-white shadow-pop'
                  : 'text-ink-200 hover:bg-white/5 hover:text-white'
              }`}
            >
              <span className="text-lg leading-none" aria-hidden>
                {item.icon}
              </span>
              {item.label}
              {active && (
                <span className="ms-auto h-2 w-2 rounded-full bg-emerald-300" />
              )}
            </Link>
          );
        })}
      </nav>

      {/* تذييل الشريط */}
      <div className="border-t border-white/10 px-4 py-4">
        <div className="mb-3 rounded-xl bg-white/5 px-3.5 py-3 text-xs leading-relaxed text-ink-300">
          <span className="mb-1 block font-bold text-white">بيئة التشغيل</span>
          {process.env.NEXT_PUBLIC_API_URL || 'http://localhost:3000/api/v1'}
        </div>
        <button
          type="button"
          onClick={logout}
          className="flex w-full items-center justify-center gap-2 rounded-xl border border-white/15 px-4 py-2.5 text-sm font-bold text-red-300 transition hover:bg-red-500/10 hover:text-red-200"
        >
          تسجيل الخروج
        </button>
        <p className="mt-3 text-center text-[11px] text-ink-500">
          الإصدار 1.0.0 — منصة العروض الذكية
        </p>
      </div>
    </aside>
  );
}
