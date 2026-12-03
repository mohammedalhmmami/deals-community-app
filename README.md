# مجتمع التخفيضات والعروض الذكي

**منصة عروض وتخفيضات مجتمعية مبنية على الموقع — للسوق السعودي.**

يكتشف المتسوقون عروضاً حقيقية موثّقة حولهم (حسب الحي والشارع والمسافة)،
ويصوّت المجتمع على مصداقية كل عرض، وتصلهم تنبيهات ذكية عند مرورهم قرب عرض
يطابق اهتماماتهم — بينما ينشر التجار عروضهم ويديرون فروعهم ويقيسون الأداء،
ويشرف المدراء على التوثيق والمحتوى والبلاغات من لوحة تحكم كاملة.

- **عربي RTL أولاً** (مع دعم إنجليزي LTR)، تصميم عصري مميز، بلا اختصارات.
- **لا تقديرات ولا بيانات وهمية:** كل رقم في الواجهات يأتي من قاعدة البيانات
  عبر الـ API — الأصوات والمشاهدات ونسخ الأكواد تُتحقق منها في الخادم.

---

## البنية

```
deals-community-app/
├── app/                  # تطبيق الجوال — Flutter (4 تبويبات + بوابة التاجر)
│   └── lib/
│       ├── core/         # إعدادات، ثوابت، خدمات الموقع والجغرافيا
│       ├── features/     # auth · onboarding · home · map · deal_detail
│       │                 # search · profile · merchant
│       └── shared/       # مكوّنات واجهة مشتركة (بطاقة العرض، الشارات…)
├── backend/              # الـ API — Node.js + TypeScript (Fastify/NestJS)
│   ├── src/
│   │   ├── config/       # إعدادات البيئة وقاعدة البيانات وRedis
│   │   ├── middleware/   # مصادقة JWT، حدود المعدل، معالجة الأخطاء
│   │   ├── routes/       # Auth · Geo · Deals · Merchants · Admin
│   │   ├── services/     # منطق الأعمال: بحث PostGIS، أصوات، تنبيهات
│   │   ├── workers/      # BullMQ: انتهاء العروض، محرك Geo-Push
│   │   └── utils/        # تحقق، تنسيق، أدوات مشتركة
│   └── prisma/           # مخطط قاعدة البيانات (Prisma)
├── database/
│   ├── migrations/       # ترحيلات PostgreSQL + PostGIS (الجداول الـ 15)
│   └── seeds/            # بذر المدن والأحياء والتصنيفات والعروض التجريبية
├── admin/                # لوحة تحكم الإدارة — Next.js 14 + TypeScript + Tailwind (RTL)
│   └── src/
│       ├── app/          # / (KPI) · /stores · /deals · /cities · /seed · /affiliates · /login
│       ├── components/   # Sidebar · StatCard · DataTable · StatusBadge · States
│       └── lib/api.ts    # عميل الـ API + الأنواع + أدوات التنسيق
├── docs/
│   └── DEPLOYMENT.md     # دليل النشر على VPS خطوة بخطوة
├── docker-compose.yml    # نشر إنتاجي بأمر واحد
└── .env.example          # متغيرات البيئة (انسخها إلى .env)
```

### التقنيات

| الطبقة | التقنية |
|---|---|
| الجوال | Flutter — قنوات أصلية لـ CoreLocation Geofencing (iOS) وGeofencingClient (Android) |
| الـ API | Node.js (TypeScript) + Fastify/NestJS + Zod/class-validator |
| قاعدة البيانات | PostgreSQL 16 + PostGIS (`GEOGRAPHY`, `ST_DWithin`, فهارس `GIST`) |
| الكاش والطوابير | Redis 7 + BullMQ |
| الوسائط | تخزين S3-compatible مع ضغط تلقائي وتحويل WebP |
| الإشعارات | Firebase Cloud Messaging + APNs |
| لوحة الإدارة | Next.js 14 + TypeScript + Tailwind CSS (RTL كامل) |
| النشر | Docker Compose — خدمة واحدة لكل طبقة مع healthchecks |

---

## التشغيل المحلي

### الطريقة السريعة: Docker Compose (موصى بها)

```bash
cp .env.example .env
# عبّئ POSTGRES_PASSWORD و JWT_SECRET في .env قبل التشغيل
docker compose up -d --build
docker compose ps

# Backend:  http://localhost:3000
# Admin:    http://localhost:3001
# Postgres: localhost:5432 · Redis: localhost:6379

# بذر البيانات الأولية (مدن، أحياء، تصنيفات، حسابات تجريبية)
docker compose exec backend npm run db:seed
```

### تشغيل كل جزء منفصلاً (للتطوير)

```bash
# 1) قاعدة البيانات والكاش فقط
docker compose up -d postgres redis

# 2) الـ Backend
cd backend
npm install
cp .env.example .env        # إن وُجد؛ وإلا أنشئه من قيم docker-compose
npm run db:migrate
npm run db:seed
npm run dev                 # http://localhost:3000

# 3) لوحة الإدارة (في نافذة طرفية جديدة)
cd admin
npm install
cp .env.example .env        # NEXT_PUBLIC_API_URL=http://localhost:3000/api/v1
npm run dev                 # http://localhost:3001

# 4) تطبيق الجوال
cd app
flutter pub get
flutter run
```

### فحص الجودة

```bash
# فحص أنواع لوحة الإدارة
cd admin && npx tsc --noEmit

# سلامة ملف النشر
python3 -c "import yaml; yaml.safe_load(open('docker-compose.yml')); print('docker-compose.yml OK')"
```

---

## الـ API — `/api/v1`

التوثيق الكامل عبر OpenAPI/Swagger على `http://localhost:3000/docs` عند تشغيل الـ Backend.
المصادقة: `Authorization: Bearer <JWT>` في كل طلب محمي.

### المصادقة

| الطريقة | المسار | الوصف |
|---|---|---|
| POST | `/auth/otp/send` | إرسال رمز OTP للجوال |
| POST | `/auth/otp/verify` | التحقق من الرمز وإصدار JWT |
| POST | `/auth/social` | دخول Apple / Google |
| POST | `/auth/refresh` | تجديد التوكن |
| DELETE | `/auth/account` | حذف الحساب نهائياً (حذف بيانات PII) |

### الجغرافيا والتصنيف

| الطريقة | المسار | الوصف |
|---|---|---|
| GET | `/cities` | قائمة المدن |
| GET | `/cities/:id/districts` | أحياء مدينة |
| GET | `/categories` | التصنيفات |
| POST | `/geo/reverse-geocode` | تحويل إحداثيات إلى مدينة/حي/شارع |

### العروض (للمتسوق)

| الطريقة | المسار | الوصف |
|---|---|---|
| GET | `/deals` | فلاتر: مدينة، حي، تصنيف، ترتيب، بحث، حد أدنى للخصم، `lat`/`lng`/`radius` |
| GET | `/deals/nearby` | بحث PostGIS عبر `ST_DWithin` + `ST_Distance` |
| GET | `/deals/:id` | تفاصيل عرض |
| POST | `/deals/:id/track` | تتبع `view` / `copy_code` / `map_click` / `external_click` |
| POST | `/deals/:id/vote` | تصويت «فعّال» / «منتهي» (صوت واحد لكل مستخدم) |
| GET/POST | `/deals/:id/comments` | تعليقات العرض |
| POST | `/deals/:id/save` | حفظ العرض في المحفظة |

### الجغرافيا والتنبيهات

| الطريقة | المسار | الوصف |
|---|---|---|
| POST | `/geo/heartbeat` | حدث دخول geofence / تغيير موقع مهم |
| GET/POST | `/alerts` | إدارة التنبيهات الذكية (كلمة / متجر / تصنيف) |
| DELETE | `/alerts/:id` | حذف تنبيه |
| PATCH | `/users/notification-settings` | نصف قطر Geo-Push، ساعات الهدوء، الحد اليومي |

### التاجر

| الطريقة | المسار | الوصف |
|---|---|---|
| POST | `/merchants/register` | تسجيل متجر + فرعه الأول |
| GET | `/merchants/dashboard` | مؤشرات: مشاهدات، نسخ أكواد، نقرات خريطة، مصداقية |
| POST | `/merchants/branches` | إضافة فرع |
| POST | `/merchants/deals` | إنشاء عرض (مع التحقق: السعر بعد الخصم < الأصلي) |
| PATCH | `/merchants/deals/:id` | تعديل / إيقاف / إعادة نشر عرض |
| POST | `/merchants/deals/:id/promote` | شراء/تفعيل باقة ترويج (تثبيت، Geo-Push، تنبيه تصنيف) |

### السلامة والإدارة

| الطريقة | المسار | الوصف |
|---|---|---|
| POST | `/reports` | بلاغ على عرض/تعليق/متجر |
| POST | `/users/:id/block` | حظر مستخدم |
| GET | `/admin/queue` | طابور الإشراف: متاجر بانتظار التوثيق + عروض + بلاغات |
| GET | `/admin/stats` | إحصاءات لوحة التحكم (عروض نشطة، متاجر، مستخدمون، بلاغات) |
| POST | `/admin/stores/:id/verify` | اعتماد/رفض توثيق متجر + تعيين شارات |
| PATCH | `/admin/deals/:id` | اعتماد/رفض/إيقاف عرض |
| POST | `/admin/reports/:id/resolve` | حل/رفض بلاغ |
| POST | `/admin/deals/curated` | نشر عرض منسّق نيابة عن متجر |
| GET | `/admin/affiliates` | المسوّقون بالعمولة وأرباحهم |
| POST | `/admin/cities` | إضافة مدينة |
| POST | `/admin/cities/:id/districts` | إضافة حي |
| POST/PATCH/DELETE | `/admin/categories[/:id]` | إدارة التصنيفات |

### الوظائف الخلفية (BullMQ)

- **عامل الانتهاء التلقائي** — كل دقيقة: ينقل العروض التي تجاوزت `expires_at` إلى `expired`
  ويزيلها من الخلاصات والخريطة.
- **محرك Geo-Push المضاد للإزعاج** — عند `POST /geo/heartbeat` يتحقق الخادم من:
  عروض `geo_push_enabled` نشطة ضمن نصف قطر المستخدم وتصنيفاته، وخارج ساعات الهدوء،
  وأقل من الحد اليومي، وآخر إشعار قبل أكثر من 4 ساعات، ولم يُبلَّغ عن المتجر/العرض
  خلال آخر 7 أيام — ثم يرسل إشعاراً واحداً مجمّعاً بالعربية.

---

## لوحة تحكم الإدارة

تعمل على `http://localhost:3001` (أو `https://admin.<domain>` في الإنتاج).

| الصفحة | الوظيفة |
|---|---|
| `/` | لوحة KPI: عروض نشطة، متاجر، مستخدمون، بلاغات + متاجر بانتظار التوثيق + أحدث البلاغات |
| `/login` | دخول المدراء عبر OTP (دور `admin` فقط) |
| `/stores` | طابور توثيق المتاجر: اعتماد/رفض + شارات (موثّق، الأعلى تقييماً، سريع التحديث) + بحث وترقيم |
| `/deals` | طابور إشراف العروض (نشر/رفض/إيقاف) + مركز البلاغات (حل/رفض) + فلاتر وبحث |
| `/cities` | إدارة المدن والأحياء والتصنيفات (إضافة، تفعيل/تعطيل، حذف) |
| `/seed` | نشر عروض منسّقة نيابة عن المتاجر مع حساب نسبة الخصم تلقائياً ومنع الخصم الوهمي |
| `/affiliates` | المسوّقون بالعمولة: أكواد الإحالة، النسب، المتاجر المُحالة، الأرباح |

كل صفحة تنادي الـ API الحقيقي وتعرض حالات التحميل والفراغ والخطأ بتصميم متسق —
لا بيانات ثابتة ولا قوائم وهمية في أي مكان.

---

## الحسابات التجريبية

تُنشأ عبر سكربت البذر: `npm run db:seed` في `backend/` (أو `docker compose exec backend npm run db:seed`).

| الحساب | الدور | بيانات الدخول |
|---|---|---|
| مدير المنصة | `admin` | الهاتف `0500000001` — رمز OTP حسب مزود الرسائل (`console` في التطوير: يظهر في سجل الـ Backend) |
| تاجر تجريبي | `merchant` | الهاتف `0500000002` — متجر موثّق بفرعين في الرياض |
| متسوق تجريبي | `shopper` | الهاتف `0500000003` — اهتمامات: مطاعم وإلكترونيات |

> ⚠️ الحسابات التجريبية للبيئة المحلية ومراجعة المتاجر فقط. لا تستخدمها في الإنتاج،
> وغيّرها أو احذفها قبل فتح المنصة للمستخدمين الحقيقيين.
> عروض منطقة مراجعة App Store (Cupertino / Mountain View) تُفعَّل فقط عبر
> `ENABLE_REVIEW_DEMO_DEALS=true`.

---

## الأذونات والامتثال

- **الموقع:** يُطلب `When In Use` أولاً؛ يُطلب `Always Allow` (للـ geofencing الخلفي)
  فقط عندما يفعّل المستخدم «التنبيهات الذكية القريبة» صراحةً، مع نص غرض واضح.
- **الدخول:** Sign in with Apple + Google + OTP، وحذف الحساب والبيانات من داخل التطبيق.
- **المحتوى:** إبلاغ/حظر على كل عرض وتعليق ومتجر، وإشراف بشري قبل النشر.
- **المدفوعات:** باقات الترويج عبر In-App Purchase فقط (Apple/Google) — لا روابط دفع خارجية
  للتعزيزات الرقمية، ولا تبادل نقرات أو حلقات مشاهدة إعلانات محفّزة.
- **الخصوصية:** `PrivacyInfo.xcprivacy` (iOS) وData Safety (Android)، واستهداف أحدث SDKs.

---

## النشر على VPS

الدليل الكامل خطوة بخطوة (المتطلبات، `.env`، الأوامر، SSL عبر Nginx + Let's Encrypt،
النسخ الاحتياطي اليومي والاستعادة، المراقبة، قائمة تحقق الأمان) في:

**[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)**

الخلاصة:

```bash
git clone https://github.com/<org>/deals-community-app.git /opt/deals-community-app
cd /opt/deals-community-app
cp .env.example .env && nano .env   # عبّئ الأسرار
docker compose up -d --build
docker compose exec backend npm run db:seed
```

---

## المساهمة والترخيص

المشروع قيد التطوير النشط. قبل أي تغيير كبير، افتح Issue يصف المشكلة والحل المقترح.
راجع `docs/DEPLOYMENT.md` قبل أي نشر إنتاجي.
