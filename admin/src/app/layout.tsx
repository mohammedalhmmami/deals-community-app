import type { Metadata } from 'next';
import AdminShell from '@/components/AdminShell';
import './globals.css';

export const metadata: Metadata = {
  title: 'لوحة تحكم الإدارة — مجتمع التخفيضات والعروض الذكي',
  description:
    'لوحة إدارة منصة العروض والتخفيضات: توثيق المتاجر، إشراف العروض، البلاغات، المدن والأحياء، النشر المنسّق، والمسوّقون بالعمولة.',
  robots: { index: false, follow: false },
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="ar" dir="rtl">
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="anonymous" />
        <link
          href="https://fonts.googleapis.com/css2?family=Tajawal:wght@400;500;700;800;900&display=swap"
          rel="stylesheet"
        />
      </head>
      <body>
        <AdminShell>{children}</AdminShell>
      </body>
    </html>
  );
}
