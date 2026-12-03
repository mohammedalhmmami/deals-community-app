/// إعدادات التطبيق — Base URL قابل للتغيير من هنا فقط.
abstract final class AppConfig {
  /// غيّر هذا السطر ليشير إلى سيرفرك (تطوير / إنتاج).
  /// مثال الإنتاج: 'https://api.deals-sa.com/api/v1'
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api/v1',
  );

  static const String appNameAr = 'مجتمع التخفيضات والعروض';
  static const String appNameEn = 'Deals Community';
  static const String appVersion = '1.0.0+1';

  /// تفعيل عروض المراجعة لمنطقة Cupertino/Mountain View (App Store Review).
  static const bool enableReviewDemoDeals = bool.fromEnvironment(
    'ENABLE_REVIEW_DEMO_DEALS',
    defaultValue: false,
  );

  // Timeouts
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);

  // Geo defaults
  static const double defaultLat = 24.7136; // الرياض
  static const double defaultLng = 46.6753;
  static const int defaultRadiusMeters = 5000;

  // Cache
  static const String hiveBoxDeals = 'cached_deals';
  static const String hiveBoxMeta = 'app_meta';
  static const Duration cacheTtl = Duration(minutes: 30);
}
