import 'package:dio/dio.dart';
import 'api_client.dart';
import 'models.dart';
import 'offline_cache.dart';
import 'recommendations.dart' as rec;
import 'user_data.dart';

/// طبقة الوصول للباكند — كل endpoints العقد (/api/v1/...) في مكان واحد.
class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();
  Dio get _dio => ApiClient.instance.dio;

  // ── Auth ───────────────────────────────────────────────────────────────
  Future<void> sendOtp(String phone) async {
    try {
      await _dio.post('/auth/otp/send', data: {'phone': phone});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<(String, String?, AppUser)> verifyOtp(
      String phone, String code) async {
    try {
      final r = await _dio
          .post('/auth/otp/verify', data: {'phone': phone, 'code': code});
      final d = r.data as Map<String, dynamic>;
      return (
        d['access_token'] as String? ?? d['token'] as String? ?? '',
        d['refresh_token'] as String?,
        AppUser.fromJson(d['user'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<(String, String?, AppUser)> socialLogin(
      String provider, String idToken) async {
    try {
      final r = await _dio.post('/auth/social',
          data: {'provider': provider, 'id_token': idToken});
      final d = r.data as Map<String, dynamic>;
      return (
        d['access_token'] as String? ?? d['token'] as String? ?? '',
        d['refresh_token'] as String?,
        AppUser.fromJson(d['user'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<(String, String?, AppUser)> emailLogin(
      String email, String password) async {
    try {
      final r = await _dio
          .post('/auth/login', data: {'email': email, 'password': password});
      final d = r.data as Map<String, dynamic>;
      return (
        d['access_token'] as String? ?? d['token'] as String? ?? '',
        d['refresh_token'] as String?,
        AppUser.fromJson(d['user'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<AppUser> me() async {
    try {
      final r = await _dio.get('/auth/me');
      return AppUser.fromJson(r.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _dio.delete('/auth/account');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // ── Geo & taxonomy ─────────────────────────────────────────────────────
  Future<List<City>> cities() async {
    try {
      final r = await _dio.get('/cities');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list.map((e) => City.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<District>> districts(String cityId) async {
    try {
      final r = await _dio.get('/cities/$cityId/districts');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list
          .map((e) => District.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<Category>> categories() async {
    try {
      final r = await _dio.get('/categories');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list
          .map((e) => Category.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> reverseGeocode(double lat, double lng) async {
    try {
      final r = await _dio
          .post('/geo/reverse-geocode', data: {'lat': lat, 'lng': lng});
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // ── Deals ──────────────────────────────────────────────────────────────
  Future<List<Deal>> deals({
    String? cityId,
    String? districtId,
    String? categoryId,
    String? sort,
    String? search,
    int? minDiscount,
    double? lat,
    double? lng,
    int? radius,
    bool? featuredOnly,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final r = await _dio.get('/deals', queryParameters: {
        if (cityId != null) 'city': cityId,
        if (districtId != null) 'district': districtId,
        if (categoryId != null) 'category': categoryId,
        if (sort != null) 'sort': sort,
        if (search != null && search.isNotEmpty) 'search': search,
        if (minDiscount != null) 'min_discount': minDiscount,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (radius != null) 'radius': radius,
        if (featuredOnly == true) 'featured': true,
        'page': page,
        'limit': limit,
      });
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list.map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<Deal>> nearbyDeals({
    required double lat,
    required double lng,
    int radius = 5000,
    String? categoryId,
  }) async {
    try {
      final r = await _dio.get('/deals/nearby', queryParameters: {
        'lat': lat,
        'lng': lng,
        'radius': radius,
        if (categoryId != null) 'category': categoryId,
      });
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list.map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Deal> dealDetail(String id) async {
    try {
      final r = await _dio.get('/deals/$id');
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return Deal.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  /// فروع العرض — تُستخرج من استجابة GET /deals/:id نفسها (حقل branches)
  /// لأن العقد لا يذكر endpoint منفصلاً للفروع.
  Future<List<Branch>> dealBranches(String dealId) async {
    try {
      final r = await _dio.get('/deals/$dealId');
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      final list = (d['branches'] as List?) ?? [];
      return list
          .map((e) => Branch.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> track(String dealId, String action) async {
    try {
      await _dio.post('/deals/$dealId/track', data: {'action': action});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Deal> vote(String dealId, String voteType) async {
    try {
      final r =
          await _dio.post('/deals/$dealId/vote', data: {'vote_type': voteType});
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return Deal.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<DealComment>> comments(String dealId) async {
    try {
      final r = await _dio.get('/deals/$dealId/comments');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list
          .map((e) => DealComment.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<DealComment> addComment(String dealId, String content) async {
    try {
      final r = await _dio
          .post('/deals/$dealId/comments', data: {'content': content});
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return DealComment.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  /// الحفظ عبر POST /deals/:id/save (العقد). إلغاء الحفظ: DELETE أولاً،
  /// وإن رفضه الباكند نعود لـ POST مع {'saved': false}.
  Future<void> saveDeal(String dealId, bool save) async {
    try {
      if (save) {
        await _dio.post('/deals/$dealId/save');
      } else {
        try {
          await _dio.delete('/deals/$dealId/save');
        } on DioException {
          await _dio.post('/deals/$dealId/save', data: {'saved': false});
        }
      }
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  /// المحفظة: GET /deals/saved إن وُجد، وإلا نسترد العروض المحفوظة
  /// من معرّفاتها المحلية عبر GET /deals/:id لكل منها.
  Future<List<Deal>> savedDeals() async {
    try {
      final r = await _dio.get('/deals/saved');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list.map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException {
      final ids = OfflineCache.instance.savedDealIds();
      final out = <Deal>[];
      for (final id in ids) {
        try {
          out.add(await dealDetail(id));
        } catch (_) {}
      }
      if (out.isEmpty && ids.isNotEmpty) {
        throw const ApiFailure('تعذر تحميل محفظتك — تحقق من الاتصال');
      }
      return out;
    }
  }

  // ── Geo heartbeat & alerts ─────────────────────────────────────────────
  Future<void> geoHeartbeat(double lat, double lng) async {
    try {
      await _dio.post('/geo/heartbeat', data: {'lat': lat, 'lng': lng});
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<List<SmartAlert>> alerts() async {
    try {
      final r = await _dio.get('/alerts');
      final list = (r.data as List?) ?? (r.data['data'] as List? ?? []);
      return list
          .map((e) => SmartAlert.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<SmartAlert> createAlert(SmartAlert alert) async {
    try {
      final r = await _dio.post('/alerts', data: alert.toJson());
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return SmartAlert.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> deleteAlert(String id) async {
    try {
      await _dio.delete('/alerts/$id');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> updateNotificationSettings(Map<String, dynamic> patch) async {
    try {
      await _dio.patch('/users/notification-settings', data: patch);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> notificationSettings() async {
    try {
      final r = await _dio.get('/users/notification-settings');
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // ── Merchant ───────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> merchantDashboard() async {
    try {
      final r = await _dio.get('/merchants/dashboard');
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> registerMerchant(
      Map<String, dynamic> payload) async {
    try {
      final r = await _dio.post('/merchants/register', data: payload);
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> createBranch(
      Map<String, dynamic> payload) async {
    try {
      final r = await _dio.post('/merchants/branches', data: payload);
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Deal> createDeal(Map<String, dynamic> payload) async {
    try {
      final r = await _dio.post('/merchants/deals', data: payload);
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return Deal.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Deal> updateDeal(String id, Map<String, dynamic> patch) async {
    try {
      final r = await _dio.patch('/merchants/deals/$id', data: patch);
      final d = r.data is Map && r.data['data'] is Map
          ? r.data['data'] as Map<String, dynamic>
          : r.data as Map<String, dynamic>;
      return Deal.fromJson(d);
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> promoteDeal(
      String id, Map<String, dynamic> payload) async {
    try {
      final r = await _dio.post('/merchants/deals/$id/promote', data: payload);
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // ── Safety ─────────────────────────────────────────────────────────────
  Future<void> report({
    required String targetType,
    required String targetId,
    required String reason,
    String? notes,
  }) async {
    try {
      await _dio.post('/reports', data: {
        'target_type': targetType,
        'target_id': targetId,
        'reason': reason,
        if (notes != null) 'notes': notes,
      });
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  Future<void> blockUser(String userId) async {
    try {
      await _dio.post('/users/$userId/block');
    } on DioException catch (e) {
      throw ApiFailure.fromDio(e);
    }
  }

  // ── مزايا متقدمة ───────────────────────────────────────────────────────
  // كل طريقة تجرّب endpoint المخصص أولاً، وإن لم يوجد (404) تعود لبديل
  // حقيقي من endpoints العقد الموجودة — لا بيانات وهمية أبداً.

  /// تحليل قائمة عروض من مغلّف السيرفر {success, data, meta}:
  /// data قد تكون List مباشرة، أو {deals: [...]} (trending)
  /// أو {items: [...]} (compare).
  List<Deal> _parseDealList(dynamic data) {
    List<dynamic> list = const [];
    if (data is List) {
      list = data;
    } else if (data is Map<String, dynamic>) {
      final inner = data['data'];
      if (inner is List) {
        list = inner;
      } else if (inner is Map<String, dynamic>) {
        final nested = inner['deals'] ?? inner['items'];
        if (nested is List) list = nested;
      }
    }
    return list.map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// كائن واحد من المغلّف {success, data} أو null.
  Map<String, dynamic>? _parseDataObject(dynamic data) {
    if (data is Map<String, dynamic>) {
      final inner = data['data'];
      if (inner is Map<String, dynamic>) return inner;
      if (inner == null) return null;
      return data;
    }
    return null;
  }

  /// «مخصّص لك»: GET /deals/recommended إن وُجد، وإلا فرز العميل
  /// لنفس عروض GET /deals حسب اهتمامات المستخدم الفعلية.
  Future<List<Deal>> recommendedDeals({
    Set<String> savedCategoryIds = const {},
    Set<String> followedStoreIds = const {},
  }) async {
    try {
      final r = await _dio.get('/deals/recommended');
      final list = _parseDealList(r.data);
      if (list.isNotEmpty) return list;
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) throw ApiFailure.fromDio(e);
    }
    final all = await deals(sort: 'popular', limit: 30);
    return rec.recommendedDeals(all,
        savedCategoryIds: savedCategoryIds,
        followedStoreIds: followedStoreIds);
  }

  /// «الأكثر رواجاً اليوم»: GET /deals/trending إن وُجد،
  /// وإلا GET /deals?sort=popular (مشاهدات + أصوات).
  Future<List<Deal>> trendingDeals() async {
    try {
      final r = await _dio.get('/deals/trending');
      final list = _parseDealList(r.data);
      if (list.isNotEmpty) return list;
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) throw ApiFailure.fromDio(e);
    }
    return deals(sort: 'popular', limit: 20);
  }

  /// البحث بالباركود/QR: GET /deals/by-barcode إن وُجد، وإلا
  /// GET /deals?search=<الكود> ثم مطابقة qr_barcode_value أو promo_code.
  Future<Deal?> dealByBarcode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;
    try {
      final r = await _dio
          .get('/deals/by-barcode', queryParameters: {'code': trimmed});
      final d = _parseDataObject(r.data);
      if (d != null && d['id'] != null) return Deal.fromJson(d);
      // السيرفر ردّ بلا عرض — لا نعود للبحث النصي إلا إن كان الرد فارغاً
      // فعلاً (deal == null)، فيُكمل البحث أدناه.
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) throw ApiFailure.fromDio(e);
    }
    final found = await deals(search: trimmed, limit: 20);
    for (final d in found) {
      if (d.qrValue == trimmed ||
          d.promoCode == trimmed ||
          d.id == trimmed) {
        return d;
      }
    }
    return null;
  }

  /// سجل سعر العرض: GET /deals/:id/price-history — السيرفر يردّ
  /// {lowest_price, highest_price, history: [{discounted_price,
  /// recorded_at}]}؛ وإلا سجل الأسعار المشاهَدة فعلياً على الجهاز.
  Future<List<PricePoint>> priceHistory(String dealId) async {
    try {
      final r = await _dio.get('/deals/$dealId/price-history');
      final obj = _parseDataObject(r.data);
      final raw = obj?['history'];
      if (raw is List && raw.isNotEmpty) {
        final points = raw.map((e) {
          final m = e as Map<String, dynamic>;
          final price = m['discounted_price'] ?? m['price'];
          return PricePoint(
            price: ((price ?? 0) as num).toDouble(),
            at: DateTime.tryParse(
                    (m['recorded_at'] ?? m['at'])?.toString() ?? '') ??
                DateTime.now(),
          );
        }).toList()
          ..sort((a, b) => a.at.compareTo(b.at));
        return points;
      }
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) throw ApiFailure.fromDio(e);
    }
    return UserData.instance.priceHistory(dealId);
  }

  /// مقارنة عروض: GET /deals/compare?ids= إن وُجد، وإلا
  /// GET /deals/:id لكل عرض — بيانات حقيقية من السيرفر.
  Future<List<Deal>> compareDeals(List<String> ids) async {
    if (ids.isEmpty) return [];
    try {
      final r = await _dio
          .get('/deals/compare', queryParameters: {'ids': ids.join(',')});
      final list = _parseDealList(r.data);
      if (list.isNotEmpty) return list;
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) throw ApiFailure.fromDio(e);
    }
    final out = <Deal>[];
    for (final id in ids) {
      try {
        out.add(await dealDetail(id));
      } catch (_) {}
    }
    return out;
  }

  /// رصيد النقاط من السيرفر: GET /users/me/points إن وُجد،
  /// وإلا null فيعرض التطبيق سجل النقاط المحلي.
  Future<int?> pointsBalance() async {
    try {
      final r = await _dio.get('/users/me/points');
      final d = r.data;
      if (d is Map) {
        final v = d['points_balance'] ?? d['balance'] ?? d['points'];
        if (v is num) return v.toInt();
      }
      if (d is num) return d.toInt();
      return null;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw ApiFailure.fromDio(e);
    }
  }

  /// لوحة التاجر المتقدمة: GET /merchants/dashboard/advanced — يردّ
  /// {totals, views_curve_7d: [{stat_date, views, ...}], best_deal, ...}.
  /// ملاحظة: الاستجابة مغلّفة {success, data} فيُفكّ الغلاف هنا.
  Future<Map<String, dynamic>> merchantAdvanced() async {
    try {
      final r = await _dio.get('/merchants/dashboard/advanced');
      return _parseDataObject(r.data) ?? {};
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return {};
      throw ApiFailure.fromDio(e);
    }
  }

  // ── المجموعات (سيرفر v2) ─────────────────────────────────────────────
  Future<List<UserCollection>> listCollections() async {
    final r = await _dio.get('/collections');
    final data = r.data;
    List<dynamic> raw = const [];
    if (data is Map<String, dynamic>) {
      final inner = data['data'];
      if (inner is List) raw = inner;
    }
    return raw
        .map((e) => UserCollection.fromServer(e as Map<String, dynamic>))
        .toList();
  }

  Future<UserCollection> createCollectionServer(String name) async {
    final r = await _dio.post('/collections',
        data: {'name_ar': name, 'is_public': false});
    final obj = _parseDataObject(r.data);
    if (obj == null) throw const ApiFailure('تعذّر إنشاء المجموعة');
    return UserCollection.fromServer(obj);
  }

  Future<void> renameCollectionServer(String id, String name) async {
    await _dio.patch('/collections/$id', data: {'name_ar': name});
  }

  Future<void> deleteCollectionServer(String id) async {
    await _dio.delete('/collections/$id');
  }

  Future<void> addDealToCollectionServer(
      String collectionId, String dealId) async {
    await _dio.post('/collections/$collectionId/deals',
        data: {'deal_id': dealId});
  }

  Future<void> removeDealFromCollectionServer(
      String collectionId, String dealId) async {
    await _dio.delete('/collections/$collectionId/deals/$dealId');
  }

  Future<List<Deal>> collectionDeals(String collectionId) async {
    final r = await _dio.get('/collections/$collectionId/deals');
    return _parseDealList(r.data);
  }

  // ── مراجعات المتاجر (سيرفر v2) ────────────────────────────────────────
  Future<({double average, int count, List<StoreReview> reviews})>
      storeReviews(String storeId) async {
    final r = await _dio.get('/stores/$storeId/reviews');
    final obj = _parseDataObject(r.data) ?? {};
    final raw = obj['reviews'];
    final reviews = <StoreReview>[];
    if (raw is List) {
      for (final e in raw) {
        reviews.add(StoreReview.fromServer(
            e as Map<String, dynamic>, storeId, ''));
      }
    }
    return (
      average: ((obj['average_rating'] ?? 0) as num).toDouble(),
      count: ((obj['reviews_count'] ?? reviews.length) as num).toInt(),
      reviews: reviews,
    );
  }

  Future<StoreReview> addStoreReview(
      String storeId, int rating, String text) async {
    final r = await _dio.post('/stores/$storeId/reviews', data: {
      'rating': rating,
      'content': text,
      'photos': <String>[],
    });
    final obj = _parseDataObject(r.data);
    if (obj == null) throw const ApiFailure('تعذّرت إضافة المراجعة');
    return StoreReview.fromServer(obj, storeId, '');
  }

  // ── النقاط والمشاركة (سيرفر v2) ───────────────────────────────────────
  /// {balance, history} من GET /users/me/points.
  Future<({int balance, List<PointEntry> history})> pointsData() async {
    final r = await _dio.get('/users/me/points');
    final obj = _parseDataObject(r.data) ?? {};
    final raw = obj['history'];
    final history = <PointEntry>[];
    if (raw is List) {
      for (final e in raw) {
        history.add(PointEntry.fromServer(e as Map<String, dynamic>));
      }
    }
    return (
      balance: ((obj['balance'] ?? 0) as num).toInt(),
      history: history,
    );
  }

  /// مشاركة عرض: POST /deals/:id/share — يمنح السيرفر +3 نقاط
  /// لأول مشاركة لكل عرض. يعيد {points_awarded, points_balance}.
  Future<Map<String, dynamic>> shareDeal(String dealId) async {
    final r = await _dio.post('/deals/$dealId/share');
    return _parseDataObject(r.data) ?? {};
  }

  // ── تنبيهات انخفاض السعر (سيرفر v2) ───────────────────────────────────
  Future<void> createPriceDropAlert(String dealId, double targetPrice) async {
    await _dio.post('/alerts/price-drop', data: {
      'deal_id': dealId,
      'target_price': targetPrice,
    });
  }

  Future<List<Map<String, dynamic>>> listPriceDropAlerts() async {
    final r = await _dio.get('/alerts/price-drop');
    final data = r.data;
    if (data is Map<String, dynamic> && data['data'] is List) {
      return (data['data'] as List)
          .map((e) => e as Map<String, dynamic>)
          .toList();
    }
    return [];
  }

  Future<void> deletePriceDropAlert(String alertId) async {
    await _dio.delete('/alerts/price-drop/$alertId');
  }
}
