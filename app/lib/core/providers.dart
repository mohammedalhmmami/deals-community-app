import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';
import 'package:deals_community/core/user_data.dart';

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
  final String sort; // latest | discount | popular | ending | nearest
  final String? search;
  final int? minDiscount;
  final bool verifiedOnly;
  final bool endingToday;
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
    this.endingToday = false,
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
    bool? endingToday,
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
        endingToday: endingToday ?? this.endingToday,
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
    var deals = await ApiService.instance.deals(
      cityId: f.cityId,
      districtId: f.districtId,
      categoryId: f.categoryId,
      sort: f.sort == 'nearest' ? 'latest' : f.sort,
      search: f.search,
      minDiscount: f.minDiscount,
      lat: f.lat,
      lng: f.lng,
      radius: f.radius,
    );
    // «الأقرب أولاً»: الباكند لا يوفّر sort بهذا الاسم، فيُفرز العميل
    // فعلياً حسب distance_meters القادمة من PostGIS.
    if (f.sort == 'nearest') {
      deals = List<Deal>.of(deals)
        ..sort((a, b) => (a.distanceMeters ?? double.infinity)
            .compareTo(b.distanceMeters ?? double.infinity));
    }
    // «ينتهي اليوم»: فلترة فعلية حسب تاريخ الانتهاء.
    if (f.endingToday) {
      final now = DateTime.now();
      deals = deals
          .where((d) =>
              d.expiresAt != null &&
              d.expiresAt!.year == now.year &&
              d.expiresAt!.month == now.month &&
              d.expiresAt!.day == now.day)
          .toList();
    }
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

/// «مخصّص لك»: اهتمامات المستخدم = تصنيفات عروضه المحفوظة،
/// والمتاجر المتابَعة = متاجر عروضه المحفوظة.
final recommendedProvider = FutureProvider<List<Deal>>((ref) async {
  final savedIds = OfflineCache.instance.savedDealIds();
  final savedCategoryIds = <String>{};
  final followedStoreIds = <String>{};
  for (final id in savedIds) {
    final d = OfflineCache.instance.cachedDealDetail(id);
    if (d != null) {
      savedCategoryIds.add(d.categoryId);
      followedStoreIds.add(d.storeId);
    }
  }
  try {
    final list = await ApiService.instance.recommendedDeals(
      savedCategoryIds: savedCategoryIds,
      followedStoreIds: followedStoreIds,
    );
    await OfflineCache.instance.cacheDeals('recommended', list);
    return list;
  } catch (_) {
    final cached = OfflineCache.instance.cachedDeals('recommended');
    if (cached.isNotEmpty) return cached;
    rethrow;
  }
});

/// «الأكثر رواجاً اليوم» مع كاش أوفلاين.
final trendingProvider = FutureProvider<List<Deal>>((ref) async {
  try {
    final list = await ApiService.instance.trendingDeals();
    await OfflineCache.instance.cacheDeals('trending', list);
    return list;
  } catch (_) {
    final cached = OfflineCache.instance.cachedDeals('trending');
    if (cached.isNotEmpty) return cached;
    rethrow;
  }
});

/// سلة المقارنة (حتى 3 عروض) — تُحفظ محلياً في UserData.
final compareTrayProvider =
    StateNotifierProvider<CompareTrayNotifier, List<String>>((ref) {
  return CompareTrayNotifier();
});

class CompareTrayNotifier extends StateNotifier<List<String>> {
  CompareTrayNotifier() : super(UserData.instance.compareIds());

  Future<bool> toggle(String dealId) async {
    final ok = await UserData.instance.toggleCompare(dealId);
    if (ok) state = UserData.instance.compareIds();
    return ok;
  }

  Future<void> clear() async {
    await UserData.instance.clearCompare();
    state = [];
  }
}

final alertsProvider = FutureProvider<List<SmartAlert>>((ref) async {
  return ApiService.instance.alerts();
});

/// حالة اتصال مبسطة — يحدّثها HomeShell من نتيجة تحميل العروض.
final offlineModeProvider = StateProvider<bool>((ref) => false);

/// المدينة والحي المختاران.
final selectedCityProvider = StateProvider<City?>((ref) => null);
final selectedDistrictProvider = StateProvider<District?>((ref) => null);
