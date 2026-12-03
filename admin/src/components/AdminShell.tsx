'use client';

import { useEffect, useState, type ReactNode } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import Sidebar from '@/components/Sidebar';
import { getToken } from '@/lib/api';

/**
 * هيكل الإدارة: Sidebar ثابت + منطقة محتوى.
 * يحرس كل الصفحات ما عدا /login: بلا توكن يُعاد التوجيه لصفحة الدخول.
 */
export default function AdminShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const [checked, setChecked] = useState(false);

  const isLoginPage = pathname === '/login';

  useEffect(() => {
    if (isLoginPage) {
      setChecked(true);
      return;
    }
    if (!getToken()) {
      router.replace('/login');
      return;
    }
    setChecked(true);
  }, [isLoginPage, router]);

  if (!checked) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-ink-50">
        <div className="flex flex-col items-center gap-3">
          <div className="h-11 w-11 rounded-full border-4 border-brand-100 border-t-brand-600 animate-spin-slow" aria-hidden />
          <p className="text-sm font-bold text-ink-500">جارٍ التحقق من الجلسة…</p>
        </div>
      </div>
    );
  }

  if (isLoginPage) {
    return <>{children}</>;
  }

  return (
    <div className="min-h-screen">
      <Sidebar />
      <div className="pe-0 lg:pe-0 lg:ps-72">
        <main className="mx-auto w-full max-w-7xl px-4 py-6 sm:px-6 lg:px-8 lg:py-8">
          {children}
        </main>
      </div>
    </div>
  );
}
