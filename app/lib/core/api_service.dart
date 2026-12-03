import 'package:dio/dio.dart';
import 'api_client.dart';
import 'models.dart';
import 'offline_cache.dart';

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
}
