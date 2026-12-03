'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { ApiError, sendOtp, verifyOtp } from '@/lib/api';

export default function LoginPage() {
  const router = useRouter();
  const [step, setStep] = useState<'phone' | 'code'>('phone');
  const [phone, setPhone] = useState('');
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSendOtp(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    try {
      await sendOtp(phone.trim());
      setStep('code');
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'تعذّر إرسال الرمز');
    } finally {
      setBusy(false);
    }
  }

  async function handleVerify(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    try {
      await verifyOtp(phone.trim(), code.trim());
      router.replace('/');
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'رمز غير صحيح');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="flex min-h-screen items-center justify-center bg-ink-900 px-4 py-10">
      <div className="w-full max-w-md animate-fade-up">
        <div className="mb-6 text-center text-white">
          <div className="mx-auto mb-4 flex h-16 w-16 items-center justify-center rounded-3xl bg-gradient-to-br from-brand-500 to-emerald-500 text-3xl font-black shadow-pop">
            %
          </div>
          <h1 className="text-2xl font-black">مجتمع التخفيضات والعروض الذكي</h1>
          <p className="mt-1 text-sm text-ink-300">لوحة تحكم الإدارة — دخول المدراء فقط</p>
        </div>

        <div className="card p-6 sm:p-8">
          {step === 'phone' ? (
            <form onSubmit={handleSendOtp} className="space-y-5">
              <div>
                <h2 className="text-lg font-black text-ink-900">تسجيل الدخول</h2>
                <p className="mt-1 text-sm text-ink-500">
                  أدخل رقم جوالك وسيصلك رمز تحقق لمرة واحدة (OTP).
                </p>
              </div>
              <div>
                <label className="label" htmlFor="phone">رقم الجوال</label>
                <input
                  id="phone"
                  type="tel"
                  dir="ltr"
                  className="input text-start"
                  placeholder="05xxxxxxxx"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  required
                  pattern="^\+?[0-9\s-]{9,15}$"
                  autoComplete="tel"
                />
              </div>
              {error && (
                <p role="alert" className="rounded-xl bg-red-50 px-3.5 py-2.5 text-sm font-bold text-red-700">
                  {error}
                </p>
              )}
              <button type="submit" className="btn-primary w-full" disabled={busy}>
                {busy ? 'جارٍ الإرسال…' : 'إرسال رمز التحقق'}
              </button>
            </form>
          ) : (
            <form onSubmit={handleVerify} className="space-y-5">
              <div>
                <h2 className="text-lg font-black text-ink-900">أدخل رمز التحقق</h2>
                <p className="mt-1 text-sm text-ink-500">
                  أُرسل الرمز إلى <span dir="ltr" className="font-bold text-ink-800">{phone}</span>
                </p>
              </div>
              <div>
                <label className="label" htmlFor="code">رمز التحقق (6 أرقام)</label>
                <input
                  id="code"
                  type="text"
                  inputMode="numeric"
                  dir="ltr"
                  className="input text-center text-xl font-black tracking-[0.5em]"
                  placeholder="••••••"
                  value={code}
                  onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
                  required
                  minLength={4}
                  maxLength={6}
                  autoComplete="one-time-code"
                />
              </div>
              {error && (
                <p role="alert" className="rounded-xl bg-red-50 px-3.5 py-2.5 text-sm font-bold text-red-700">
                  {error}
                </p>
              )}
              <button type="submit" className="btn-primary w-full" disabled={busy}>
                {busy ? 'جارٍ التحقق…' : 'تأكيد الدخول'}
              </button>
              <button
                type="button"
                className="btn-ghost w-full"
                onClick={() => {
                  setStep('phone');
                  setCode('');
                  setError(null);
                }}
              >
                تغيير رقم الجوال
              </button>
            </form>
          )}
        </div>

        <p className="mt-5 text-center text-xs leading-relaxed text-ink-400">
          الدخول مقصور على حسابات دور <span className="font-bold text-ink-200">admin</span>.
          تُسجَّل كل إجراءات الإشراف في سجل التدقيق.
        </p>
      </div>
    </div>
  );
}
