import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';

/// موفّرات البيانات (Riverpod) — مع كاش أوفلاين كبديل عند انقطاع الشبكة.

final citiesProvider = FutureProvider<List<City>>((ref) async {
  return ApiService.instance.cities();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  return ApiService.instance.categories();
});

class DealsFilter {
  final String? cityId;
  final String? districtId;
  final String? categoryId;
  final String sort; // latest | discount | popular | ending
  final String? search;
  final int? minDiscount;
  final bool verifiedOnly;
  final double? lat;
  final double? lng;
  final int? radius;
  const DealsFilter({
    this.cityId,
    this.districtId,
    this.categoryId,
    this.sort = 'latest',
    this.search,
    this.minDiscount,
    this.verifiedOnly = false,
    this.lat,
    this.lng,
    this.radius,
  });
  DealsFilter copyWith({
    String? cityId,
    String? districtId,
    String? categoryId,
    String? sort,
    String? search,
    int? minDiscount,
    bool? verifiedOnly,
    double? lat,
    double? lng,
    int? radius,
  }) =>
      DealsFilter(
        cityId: cityId ?? this.cityId,
        districtId: districtId ?? this.districtId,
        categoryId: categoryId ?? this.categoryId,
        sort: sort ?? this.sort,
        search: search ?? this.search,
        minDiscount: minDiscount ?? this.minDiscount,
        verifiedOnly: verifiedOnly ?? this.verifiedOnly,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        radius: radius ?? this.radius,
      );
  String get cacheKey =>
      'deals_${cityId}_${districtId}_${categoryId}_${sort}_${search}_${minDiscount}';
}

final dealsFilterProvider =
    StateProvider<DealsFilter>((ref) => const DealsFilter());

final dealsProvider = FutureProvider<List<Deal>>((ref) async {
  final f = ref.watch(dealsFilterProvider);
  try {
    final deals = await ApiService.instance.deals(
      cityId: f.cityId,
      districtId: f.districtId,
      categoryId: f.categoryId,
      sort: f.sort,
      search: f.search,
      minDiscount: f.minDiscount,
      lat: f.lat,
      lng: f.lng,
      radius: f.radius,
    );
    await OfflineCache.instance.cacheDeals(f.cacheKey, deals);
    return deals;
  } catch (_) {
    // أوفلاين: أعد النسخة المحفوظة بدل الخطأ.
    final cached = OfflineCache.instance.cachedDeals(f.cacheKey);
    if (cached.isNotEmpty) return cached;
    rethrow;
  }
});

final featuredDealsProvider = FutureProvider<List<Deal>>((ref) async {
  try {
    final deals = await ApiService.instance.deals(featuredOnly: true, limit: 8);
    await OfflineCache.instance.cacheDeals('featured', deals);
    return deals;
  } catch (_) {
    final cached = OfflineCache.instance.cachedDeals('featured');
    if (cached.isNotEmpty) return cached;
    rethrow;
  }
});

final savedDealsProvider = FutureProvider<List<Deal>>((ref) async {
  return ApiService.instance.savedDeals();
});

final alertsProvider = FutureProvider<List<SmartAlert>>((ref) async {
  return ApiService.instance.alerts();
});

/// حالة اتصال مبسطة — يحدّثها HomeShell من نتيجة تحميل العروض.
final offlineModeProvider = StateProvider<bool>((ref) => false);

/// المدينة والحي المختاران.
final selectedCityProvider = StateProvider<City?>((ref) => null);
final selectedDistrictProvider = StateProvider<District?>((ref) => null);
