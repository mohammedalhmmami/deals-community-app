# مجتمع التخفيضات والعروض الذكي — Backend API

Node.js 20+ · TypeScript (strict) · Fastify 5 · PostgreSQL 16 + PostGIS · Redis + BullMQ · Zod.

## التشغيل السريع (Docker — يُبنى عبر docker-compose في جذر المشروع)

```bash
cp backend/.env.example backend/.env   # عبّئ JWT_SECRET (32 حرفاً على الأقل)
docker compose up --build              # postgres+postgis, redis, api
```

## التشغيل المحلي

```bash
cd backend
npm install
# قاعدة البيانات:
psql "$DATABASE_URL" -f ../database/migrations/001_init.sql
npm run seed                            # 8 مدن، 13 حياً، 8 فئات، 20 عرضاً
npm run dev                             # http://localhost:3000
```

الحسابات التجريبية (كلمة المرور `Demo1234!`):
`demo@deals.sa` (متسوق) · `merchant@deals.sa` (تاجر) · `admin@deals.sa` (مدير).

عرضا المراجعة (Cupertino / Mountain View) يُدرجان فقط عند `ENABLE_REVIEW_DEMO_DEALS=true`.

## البنية

```
src/
  server.ts            نقطة الدخول + إيقاف نظيف
  app.ts               Fastify + CORS + request-id + rate limit عام + /health
  config/              env (Zod) · db (pg Pool + withTx) · redis · logger (JSON)
  middleware/          auth (JWT + role guard) · rateLimit (token bucket) · errorHandler
  utils/               errors (رموز موحّدة) · geo (PostGIS/Haversine) · otp (Redis/Map)
                       pagination · validation (كل DTOs بـ Zod) · idempotency
  services/            auth · deals · geo · alerts · merchants · admin (منطق الأعمال)
  routes/              auth · geo · deals · alerts · merchants · admin · safety
  workers/             queues (BullMQ) · geoPushWorker (anti-spam) · expiryWorker (كل دقيقة)
```

## قواعد التصميم الملزمة

- **أخطاء موحّدة:** كل خطأ `{ success:false, error:{ code, message, details? } }` والرموز:
  `VALIDATION_ERROR, UNAUTHORIZED, FORBIDDEN, NOT_FOUND, CONFLICT, RATE_LIMITED,
  OTP_INVALID, OTP_EXPIRED, OTP_TOO_MANY_ATTEMPTS, ALREADY_VOTED, ALREADY_EXISTS,
  INVALID_STATE, INTERNAL_ERROR`.
- **التحقق:** كل DTO يُفحص بـ Zod صارماً (منها: `discounted_price < original_price`
  ونسبة الخصم تطابق السعرين ±2%).
- **Idempotency:** التتبع والتصويت يقبلان ترويسة `Idempotency-Key`؛ إعادة الإرسال
  لا تضاعف العدادات. التصويت محمي أيضاً بـ `UNIQUE(deal_id, user_id)` في قاعدة البيانات.
- **العدادات ذرية:** `UPDATE … SET col = col + 1` داخل معاملة؛ عدادات الأصوات
  تتزامن عبر trigger في قاعدة البيانات.
- **Auto-flag:** عند وصول أصوات `expired_or_fake` إلى `VOTE_AUTO_FLAG_THRESHOLD` (افتراضي 5)
  ينتقل العرض إلى `pending_review`.
- **Geo-Push anti-spam (العامل):** تنبيهات مفعّلة + خارج quiet hours (Asia/Riyadh) +
  أقل من الحد اليومي (3) + آخر push قبل >4 ساعات + المتجر لم يُبلَّغ عنه خلال 7 أيام —
  ثم push واحد مجمّع عبر FCM.
- **Auto-expiry:** عامل BullMQ كل دقيقة ينهي العروض والتثبيتات والرادار والترقيات المنتهية.
- **OTP:** 6 أرقام، 5 دقائق، 5 محاولات؛ في التطوير يُطبع في السجلات المنظمة فقط
  (المزوّد الحقيقي يوصل عبر واجهة `SmsProvider`).
- **المواقع:** كل استعلام قريب يستخدم `ST_DWithin` + `ST_Distance` على فهرس GIST
  في `store_branches.location`؛ الـ reverse-geocode من جدول الأحياء نفسه بلا مزود خارجي.

## التوثيق

`backend/openapi.yaml` — يطابق الكود حرفياً (كل المسارات والـ DTOs ورموز الأخطاء).
