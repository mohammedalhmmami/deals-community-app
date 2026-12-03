# Flutter app — مجتمع التخفيضات والعروض الذكي

تطبيق Flutter كامل (عربي RTL أولاً + إنجليزي) لمنصة عروض مجتمعية حسب الموقع
للسوق السعودي. يعمل مع الباكند في `../backend` عبر REST `/api/v1`.

## التشغيل

```bash
cd app
flutter pub get
# غيّر الـ Base URL عند الحاجة:
flutter run --dart-define=API_BASE_URL=https://api.deals-sa.com/api/v1
```

الافتراضي: `http://localhost:3000/api/v1` (يُغيَّر من `lib/core/config.dart`).

مجلدا `android/` و`ios/` مولّدان من قالب Flutter. حزمة iOS موحّدة
`com.nebra.dealscommunity` واسم التطبيق الظاهر «مجتمع التخفيضات»،
وأيقونته ذهبية % على زمردي (`docs/app-icon-1024.png`، 19 مقاساً مولّدة)،
مع أذونات الموقع والإشعارات في `AndroidManifest.xml`، ونصوص الغرض من الموقع
و`PrivacyInfo.xcprivacy` (مسجّل في `project.pbxproj`) في `ios/Runner/`.

## البنية

```
lib/
  main.dart                    # نقطة الدخول (RTL + ProviderScope + Router)
  core/
    config.dart                # Base URL + ثوابت (قابل للتغيير من سطر واحد)
    design_system.dart         # Design System: ألوان ذهبي/زمردي، مقاسات 4/8/12/16، ظلال
    theme.dart                 # Light + Dark مصممان بعناية (Dark ليس عكس ألوان)
    router.dart                # GoRouter + guards + انتقالات ناعمة + Hero
    api_client.dart            # Dio + Interceptor (توكن + تجديد 401 تلقائي)
    api_service.dart           # كل endpoints العقد في مكان واحد
    auth_store.dart            # Riverpod: JWT في Secure Storage + ملف محفوظ
    offline_cache.dart         # Hive: عروض + أكواد + محفوظات دون اتصال
    location_service.dart      # Geolocator — WhenInUse أولاً، Always عند التفعيل فقط
    geofence_service.dart      # تنبيهات ذكية: significant-change stream + heartbeat
    models.dart                # نماذج مطابقة لـ schema الباكند
    providers.dart             # Riverpod providers (مدن، تصنيفات، عروض، تنبيهات)
    utils.dart                 # تنسيق أسعار/مسافات + Haptics
  features/
    onboarding/                # 3 شرائح RTL
    auth/                      # OTP هاتف + بريد + Apple/Google + ضيف
    home/                      # Shell (4 تبويبات) + الرئيسية (مدينة، بحث، شبكة تصنيفات 60dp، carousel، فرز)
    deal_detail/               # معرض zoom + شروط + فروع + نسخ كود / QR / تنقّل + تصويت + تعليقات + إبلاغ/حظر
    map/                       # flutter_map + نقطة زرقاء + pins ملوّنة بنسبة الخصم + clustering + Bottom Sheet + فلاتر مسافة
    search/                    # بحث فوري + سجل + رائجة + فلاتر modal + مدير تنبيهات CRUD
    notifications/             # شاشة الإشعارات (جرس الرئيسية): تنبيهات + إعدادات geo
    profile/                   # نقاط + إحالة + محفظتي (4 تبويبات) + إعدادات + حذف حساب
    merchant/                  # تسجيل متجر + فرع على الخريطة + لوحة KPI + معالج عرض بخطوتين + ترويج Geo-Push
  shared/widgets/              # deal_card, glass_card, states (تحميل/فارغ/خطأ/أوفلاين/رفض إذن)، countdown_timer، category_chip، price_history_card
  l10n/app_strings.dart        # نصوص عربي/إنجليزي
  features/
    recommended/               # «مخصّص لك» + «الأكثر رواجاً اليوم» مع شارات ترند
    scan/                      # ماسح باركود/QR بالكاميرا + إدخال يدوي
    collections/               # مجموعاتي CRUD + تفاصيل المجموعة
    points/                    # نقاطي ومكافآتي: رصيد + مستويات + سجل
    store/                     # صفحة المتجر: مصداقية + تقييم نجوم + مراجعات مع صور
    compare/                   # مقارنة حتى 3 عروض جنباً إلى جنب
    merchant/views_chart.dart  # منحنى مشاهدات 7 أيام + أفضل عرض
```

## المزايا المتقدمة (v1.1)

كل مزية شاشة ومسار حقيقيان في GoRouter، وكل فعل مربوط بالـ API أو
بتخزين محلي حقيقي (Hive) — بلا شاشات وهمية:

| الميزة | المسار | كيف تعمل فعلياً |
|---|---|---|
| مخصّص لك | `/for-you` | `GET /deals/recommended` إن وُجد، وإلا فرز العميل لعروض `GET /deals?sort=popular` حسب تصنيفات محفوظاتك ومتاجرك (`core/recommendations.dart`) |
| الأكثر رواجاً اليوم | قسم في `/for-you` + الرئيسية | `GET /deals/trending` إن وُجد، وإلا `GET /deals?sort=popular`؛ شارات ترند #1 ذهبية/#2 فضية/#3 برونزية |
| ماسح باركود/QR | `/scan` | كاميرا حقيقية (`mobile_scanner`) + إدخال يدوي → `GET /deals/by-barcode` إن وُجد، وإلا مطابقة `qr_barcode_value`/`promo_code` في نتائج `GET /deals?search=`؛ و«لا عرض لهذا الكود» مع زر بحث مشابه |
| سجل سعر العرض | قسم في `/deals/:id` | `GET /deals/:id/price-history` (سيرفر v2: `{history: [{discounted_price, recorded_at}]}`) + رسم بياني + زر «نبّهني عند انخفاض السعر» ينشئ تنبيهاً سيرفرياً `POST /alerts/price-drop` مع نسخة محلية تُفعَّل عند الانخفاض فعلاً؛ دون اتصال سجل أسعار مشاهَدة فعلياً على الجهاز |
| مجموعاتي | `/collections` ، `/collections/:id` | CRUD كامل سيرفري (`/collections`: `name_ar`، `deals_count`) — إنشاء/تسمية/حذف وإضافة عروض من تفاصيل أي عرض؛ Hive بديل للضيف/دون اتصال |
| نقاطي ومكافآتي | `/points` | `GET /users/me/points` (سيرفر v2: رصيد + سجل فعليان)؛ قيم السيرفر: تصويت +5، حفظ +2، مشاركة +3، مراجعة +10، تنبيه سعر متحقق +2؛ بلا منح محلي مكرر؛ مستويات برونزي/فضي/ذهبي/بلاتيني مع شريط تقدّم؛ دون اتصال يُعرض السجل المحلي |
| تقييم المتجر | `/stores/:id` | نجوم 1–5 + نص + صور من المعرض (`image_picker`) — `GET/POST /stores/:id/reviews` (سيرفر v2: متوسط + عدد + قائمة؛ الصور تُرسَل `[]` لأن السيرفر يتوقع روابط URL، وتُحفظ الصور المحلية في نسخة الجهاز)؛ المشاركة تمنح +10 نقاط سيرفرياً |
| مقارنة عروض | `/compare` | زر «قارن» في كل بطاقة عرض وتفاصيله (حتى 3) → `GET /deals/compare` (سيرفر v2: `{items, best}`)، وإلا `GET /deals/:id` لكل عرض؛ جدول سعر/خصم/مسافة/مصداقية/أصوات/انتهاء مع تمييز الأفضل |
| لوحة تاجر متقدمة | قسم في `/merchant/dashboard` | منحنى مشاهدات 7 أيام من `GET /merchants/dashboard/advanced` (سيرفر v2: `views_curve_7d: [{stat_date, views, ...}]` + `best_deal`)، وإلا أعمدة مشاهدات حقيقية حسب العرض من لوحة التحكم |
| فلتر «ينتهي اليوم» | الرئيسية | فلترة فعلية حسب تاريخ الانتهاء بعد جلب العروض |
| ترتيب «الأقرب أولاً» | الرئيسية | فرز فعلي حسب `distance_meters` القادمة من PostGIS (الباكند لا يوفّر sort بهذا الاسم) |
| مشاركة بصورة بطاقة | تفاصيل العرض | بطاقة PNG حقيقية تُرسم بالـ Canvas (عنوان + خصم + أسعار + كود + رابط) وتُشارك عبر `share_plus` |
| حفظ QR دون اتصال | مودال QR في تفاصيل العرض | تفاصيل العرض + الكود تُحفظ في Hive وتُفتح دون اتصال من المحفظة |

### تكامل السيرفر v2 (backend `0e6cfb0` — migration 002)
كل endpoints المزايا المتقدمة موجودة الآن في الباكند وتُستخدم سيرفراً أولاً
مع بديل حقيقي موثق في الجدول أعلاه (لا بيانات وهمية: كل بديل مبني من API
موجود أو أفعال/أسعار حقيقية مسجلة على الجهاز):
`GET /deals/recommended` ،`GET /deals/trending` (يردّ `{window, deals}`)،
`GET /deals/by-barcode` (يردّ العرض أو `null`)،
`GET /deals/:id/price-history` (`{lowest_price, highest_price, history}`)،
`POST /alerts/price-drop` و`GET/DELETE /alerts/price-drop`،
`/collections` CRUD كامل + `GET /collections/:id/deals`،
`GET /users/me/points` (`{balance, history}`)،
`POST /deals/:id/share` (+3 نقاط لأول مشاركة)،
`GET/POST /stores/:id/reviews`،
`GET /deals/compare` (`{items, best}`)،
`GET /merchants/dashboard/advanced` (`views_curve_7d` + `best_deal`).
ملاحظات: المشاركة تُمنح نقاطها من `POST /deals/:id/share` فقط (لا مشاركة
محلية تُمنح نقاطاً)؛ ونسخ الكود لا يمنح نقاطاً في السيرفر؛ وصور المراجعات
لا تُرفع لأن السيرفر يتوقع روابط URL — رفع الصور يحتاج endpoint مخصصاً.

## التقنيات (الأقوى المتاحة)

| المجال | الأداة |
|---|---|
| شبكة | Dio + Interceptors + تجديد توكن 401 |
| حالة | flutter_riverpod |
| تنقّل | go_router (guards + انتقالات مخصصة) |
| خريطة/موقع | flutter_map + Geolocator (stream بفلتر مسافة موفّر للبطارية) |
| تخزين آمن | flutter_secure_storage (التوكن والملف فقط) |
| أوفلاين | hive_flutter |
| باركود | qr_flutter (عرض) + mobile_scanner (مسح بالكاميرا) |
| صور مراجعات | image_picker |
| ملفات مؤقتة | path_provider (صورة بطاقة المشاركة) |
| خطوط | Google Fonts (Tajawal/Cairo) |

## التصميم — الاتجاه 8 (المعدّل)

- أيقونات تصنيفات متوسطة (60dp) ملوّنة بلون مميز لكل تصنيف مع تسمية تحتها،
  وباقي المساحة لبطاقات العروض.
- بطاقة عرض احترافية: صورة عالية، شارة خصم متدرجة، سعر قبل/بعد، مسافة وحي
  وشارع، مصداقية المتجر، عدّاد تنازلي حي، Haptics عند النسخ والتصويت.
- كل حالة مصممة: تحميل (shimmer)، فارغ، خطأ، أوفلاين، رفض إذن — بنص عربي
  واضح وزر فعل حقيقي.

## الأمان

- التوكن في `flutter_secure_storage` فقط — لا SharedPreferences ولا كود ثابت،
  ويُمسح عند تسجيل الخروج وحذف الحساب (مع مسح كاش Hive والملف المحلي).
- لا كلمات مرور ولا مفاتيح API ولا أسرار في الكود إطلاقاً (راجع `grep` أدناه).
- كل مدخل يُتحقق منه قبل الإرسال (نماذج + تحقق أسعار يمنع الخصم الوهمي)،
  وكل رد سيرفر يُفحص بأمان (لا ثقة عمياء — `try/catch` + قيم افتراضية).
- روابط المتجر الخارجية تفتح في متصفح داخل التطبيق (`inAppWebView`) فقط؛
  التنقّل للخرائط فقط يفتح تطبيق الخرائط (intent تنقّل وليس رابط ويب).
- لا تنفيذ لأي كود من السيرفر. الإبلاغ والحظر يعملان عبر `/reports` و`/users/:id/block`.
- حذف الحساب: `DELETE /auth/account` + مسح التوكن والملف والكاش محلياً.

## تدفقات مكتملة حتى النهاية

- OTP: إرسال → تحقق 6 أرقام → JWT → الرئيسية.
- نسخ كود: نسخ + `POST /deals/:id/track (copy_code)` + حفظ محلي + فتح المتجر in-app.
- تصويت: `POST /deals/:id/vote` → تحديث العداد من السيرفر.
- حفظ: `POST /deals/:id/save` → يظهر في محفظتي (مع بديل محلي عبر معرّفات Hive).
- إنشاء عرض: معالج خطوتين → `POST /merchants/deals` → فتح تفاصيل العرض المنشور.
- بحث/فلاتر: `GET /deals` بالفلاتر الفعلية (مدينة/تصنيف/نوع/حد أدنى للخصم/موثّق).
- خريطة: `GET /deals/nearby?lat&lng&radius` بإحداثيات حقيقية من `lat/lng` في الاستجابة.
- تنبيهات: CRUD عبر `/alerts` + إعدادات عبر `PATCH /users/notification-settings`.

## ملاحظات صادقة — ما يحتاج إعداداً خارج الكود

1. **Sign in with Apple / Google**: الكود حقيقي (`sign_in_with_apple` +
   `google_sign_in` → `POST /auth/social`)، لكنه يحتاج إعداداً أصلياً:
   `GoogleService-Info.plist` / `google-services.json` + تفعيل capability
   في Xcode + Client IDs في Google Cloud. دونها يفشل تسجيل الدخول برسالة واضحة.
2. **استقبال Push (FCM/APNs)**: الباكند يرسل عبر FCM/APNs، والتطبيق يرسل
   `geo_alerts_enabled` و`fcm_tokens` عبر الإعدادات، لكن حزمة
   `firebase_messaging` وتسجيل التوكن تتطلب مشروع Firebase بإعداداته
   (`google-services.json` / `GoogleService-Info.plist`) — غير مضمّنة هنا.
   الـ heartbeat الجغرافي ومحرك مكافحة الإزعاج يعملان من جهة السيرفر.
3. **Geofencing**: يُنفَّذ عبر Geolocator stream بفلتر مسافة (significant change)
   + `POST /geo/heartbeat` للسيرفر الذي يقرر الإرسال — وليس عبر
   `GeofencingClient` / `CLRegion` الأصليين مباشرةً (يمكن إضافتهما عبر
   platform channels لاحقاً دون تغيير الواجهة).
4. **رفع صور العروض**: معالج التاجر لا يرفع صوراً لأن العقد لا يذكر endpoint
   رفع (S3 presigned) — العروض تُنشأ بلا صور حتى يُضاف.
5. **endpoints المفترضة اختيارياً**: `GET /deals/saved` و`GET /auth/me`
   غير مذكورين في العقد؛ التطبيق يجربهما أولاً ثم يعود لبدائل حقيقية
   (معرّفات محفوظة في Hive + ملف مستخدم محفوظ في Secure Storage).
6. **بيانات الخريطة**: الـ pins تستخدم `lat/lng` من استجابة `/deals/nearby`؛
   إن لم يرسلها الباكند، تظهر العروض في القائمة السفلية فقط دون pins.

## التحقق

```bash
flutter analyze
flutter test
grep -rn "TODO\|FIXME\|Placeholder\|lorem" lib/   # يجب أن يكون فارغاً
grep -rn "api_key\|password\s*=\|sk-" lib/        # يجب أن يكون فارغاً
```

## استخراج IPA احترافي (GitHub Actions — الطريق الصحيح)

لا يمكن بناء IPA على Linux (يحتاج Xcode)، فالبناء يتم على macOS runner
عبر `.github/workflows/build-ipa.yml`:

1. **أنشئ مستودعاً على GitHub** (حساب يعمل — حساب `museai2222@gmail.com`
   موقوف سابقاً فلا تستخدمه)، وادفع هذا المشروع:
   ```bash
   git remote add origin git@github.com:<USER>/<REPO>.git
   git push -u origin main
   ```
2. **حدّد عنوان الـ API للإنتاج** قبل البناء، وإلا بقي الافتراضي:
   Settings → Secrets and variables → Actions → Variables → New variable
   `API_BASE_URL` = `https://api.deals-sa.com/api/v1`
   (يُمرَّر كـ `--dart-define`؛ إن لم يُضبط لا يُمرَّر شيء).
3. **شغّل الـ workflow**: Actions → «Build IPA (unsigned)» → Run workflow
   (أو تلقائياً عند أي push إلى `main` يمسّ `app/`).
4. **نزّل الـ IPA**: من صفحة التشغيل → Artifacts → `deals-ipa`
   → ملف `DealsCommunity-unsigned.ipa` (محفوظ 30 يوماً).
5. **التثبيت على الآيفون**: الـ IPA **غير موقّع** — وقّعه وثبّته عبر
   SideStore / AltStore بالشهادة الشخصية (كما في مشاريع nebra السابقة)،
   أو وقّعه في Xcode بحساب مطور مدفوع للنشر على App Store.

ما يفعله الـ workflow بالترتيب: `flutter pub get` → `flutter analyze`
(صفر أخطاء) → `flutter test` → `flutter build ipa --release --no-codesign`
→ تجميع `Payload/Runner.app` إلى IPA عند الحاجة → رفع Artifact.

> ملاحظات النشر: دخول Apple/Google يحتاج `GoogleService-Info.plist` /
> `google-services.json` وإعداد OAuth قبل أن يعملا؛ واستقبال Push يحتاج
> مشروع Firebase وربط `firebase_messaging`؛ ورفع صور العروض يحتاج endpoint
> رفع (S3 presigned) لم يُضف بعد. هذه إعدادات خارج الكود، لا تمنع البناء.
