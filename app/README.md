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
  shared/widgets/              # deal_card, glass_card, states (تحميل/فارغ/خطأ/أوفلاين/رفض إذن)، countdown_timer، category_chip
  l10n/app_strings.dart        # نصوص عربي/إنجليزي
```

## التقنيات (الأقوى المتاحة)

| المجال | الأداة |
|---|---|
| شبكة | Dio + Interceptors + تجديد توكن 401 |
| حالة | flutter_riverpod |
| تنقّل | go_router (guards + انتقالات مخصصة) |
| خريطة/موقع | flutter_map + Geolocator (stream بفلتر مسافة موفّر للبطارية) |
| تخزين آمن | flutter_secure_storage (التوكن والملف فقط) |
| أوفلاين | hive_flutter |
| باركود | qr_flutter |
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
