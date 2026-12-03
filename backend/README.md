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
psql "$DATABASE_URL" -f ../database/migrations/002_advanced.sql   # المزايا المتقدمة
npm run seed                            # 8 مدن، 13 حياً، 8 فئات، 20 عرضاً + بيانات المزايا المتقدمة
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
                       points (النقاط) · price (سجل الأسعار + تنبيهات الانخفاض)
                       discovery (توصيات + ترند + باركود + مقارنة)
                       collections · reviews (تقييم المتاجر) · merchantAnalytics
  routes/              auth · geo · deals · advanced (كل المزايا المتقدمة) · alerts · merchants · admin · safety
  workers/             queues (BullMQ) · geoPushWorker (anti-spam) · expiryWorker (كل دقيقة)
                       priceDropWorker (لقطة أسعار + تنبيهات انخفاض كل 6 ساعات)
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
- **سجل الأسعار (Migration 002):** `price_history` يُكتب عند إنشاء العرض وعند كل تغيير
  سعر وفي لقطة دورية كل 6 ساعات؛ `GET /deals/:id/price-history` يعيد السجل +
  أدنى/أعلى سعر. تنبيهات انخفاض السعر (`POST /alerts/price-drop` بهدف سعري أو
  نسبة انخفاض) يفحصها العامل نفسه ويرسل push عبر FCM (بلا مفتاح: يُسجَّل فقط).
- **التوصيات:** `GET /deals/recommended` بنقاط موضحة في الكود: اهتمامات +30،
  فئات صوّت/حفظ +15، مدينة +20، حي +10، خصم ×0.30، مصداقية ×4، حداثة ≤7d +10
  / ≤30d +5، شعبية ≤10، قرب ≤2كم +15 / ≤5كم +8. الترند `GET /deals/trending`
  من أحداث 24 ساعة حقيقية (أصوات ×10 + تعليقات ×5)، مع fallback موثق.
- **الباركود والمقارنة:** `GET /deals/by-barcode?code=` يطابق `qr_barcode_value`
  ثم `promo_code`؛ `GET /deals/compare?ids=a,b,c` (2-4 عروض) مع الأفضل في كل محور.
- **المجموعات:** CRUD كامل `/collections` + إضافة/إزالة عروض؛ العامة للجميع
  والخاصة لمالكها فقط.
- **النقاط (anti-spam على مستوى DB):** تصويت صحيح أول +5، حفظ +2، مشاركة +3،
  تقييم +10، انخفاض سعر +2 — `UNIQUE(user_id, dedupe_key)` في `points_ledger`
  + `ON CONFLICT DO NOTHING` يجعل المنح ذرياً فلا نقاط مكررة أبداً.
  `GET /users/me/points` يعيد الرصيد والسجل.
- **تقييم المتاجر:** `GET/POST /stores/:id/reviews` (نجوم 1-5 + حتى 5 صور)،
  تقييم واحد لكل مستخدم (upsert)، وصاحب المتجر لا يقيّم متجره، ومصداقية المتجر
  = متوسط التقييمات عبر trigger في قاعدة البيانات.
- **إحصاءات التاجر المتقدمة:** `GET /merchants/dashboard/advanced` — منحنى 7 أيام
  من فرق لقطات `deal_daily_stats` اليومية (لا تقدير)، أفضل عرض، مصادر النقرات
  (نسخ كود / خريطة / خارجي)، وتوزيع الأصوات.
- **OTP:** 6 أرقام، 5 دقائق، 5 محاولات؛ في التطوير يُطبع في السجلات المنظمة فقط
  (المزوّد الحقيقي يوصل عبر واجهة `SmsProvider`).
- **المواقع:** كل استعلام قريب يستخدم `ST_DWithin` + `ST_Distance` على فهرس GIST
  في `store_branches.location`؛ الـ reverse-geocode من جدول الأحياء نفسه بلا مزود خارجي.

## التوثيق

`backend/openapi.yaml` — يطابق الكود حرفياً (كل المسارات والـ DTOs ورموز الأخطاء).
