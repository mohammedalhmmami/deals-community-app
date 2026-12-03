import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'config.dart';

/// عميل API — Dio مع Interceptor للتوكن وتجديد 401 تلقائياً.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  late final Dio dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: AppConfig.connectTimeout,
    receiveTimeout: AppConfig.receiveTimeout,
    headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
  ))
    ..interceptors.add(_AuthInterceptor(this));

  Future<String?> get accessToken => _secure.read(key: _accessKey);
  Future<String?> get refreshToken => _secure.read(key: _refreshKey);

  Future<void> saveTokens(String access, String? refresh) async {
    await _secure.write(key: _accessKey, value: access);
    if (refresh != null) {
      await _secure.write(key: _refreshKey, value: refresh);
    }
  }

  Future<void> clearTokens() async {
    await _secure.delete(key: _accessKey);
    await _secure.delete(key: _refreshKey);
  }

  // ملف المستخدم المحفوظ محلياً (للاستعادة دون الاعتماد على endpoint
  // غير مذكور في العقد) — يُمسح مع التوكن عند الخروج/حذف الحساب.
  static const _userKey = 'user_profile';
  Future<void> saveUserProfile(String json) =>
      _secure.write(key: _userKey, value: json);
  Future<String?> readUserProfile() => _secure.read(key: _userKey);
  Future<void> clearUserProfile() => _secure.delete(key: _userKey);

  Future<bool> get isLoggedIn async => (await accessToken)?.isNotEmpty == true;

  Future<Response<Map<String, dynamic>>> refreshAccessToken() async {
    final refresh = await refreshToken;
    if (refresh == null || refresh.isEmpty) {
      throw DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          error: 'No refresh token');
    }
    final res = await Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl)).post(
      '/auth/refresh',
      data: {'refresh_token': refresh},
    );
    final data = res.data as Map<String, dynamic>;
    final newAccess = (data['access_token'] ?? data['token'] ?? '') as String;
    final newRefresh = data['refresh_token'] as String?;
    if (newAccess.isEmpty)
      throw DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          error: 'Empty access token');
    await saveTokens(newAccess, newRefresh);
    return Response<Map<String, dynamic>>(
      requestOptions: RequestOptions(path: '/auth/refresh'),
      data: data,
      statusCode: res.statusCode,
    );
  }
}

class _AuthInterceptor extends Interceptor {
  final ApiClient _client;
  bool _refreshing = false;
  _AuthInterceptor(this._client);

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _client.accessToken;
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401 &&
        !_refreshing &&
        !err.requestOptions.path.contains('/auth/')) {
      _refreshing = true;
      try {
        await _client.refreshAccessToken();
        final token = await _client.accessToken;
        final opts = err.requestOptions;
        opts.headers['Authorization'] = 'Bearer $token';
        final retry = await _client.dio.fetch(opts);
        _refreshing = false;
        return handler.resolve(retry);
      } catch (_) {
        _refreshing = false;
        await _client.clearTokens();
      }
    }
    handler.next(err);
  }
}

/// خطأ API موحّد برسالة عربية ودّية.
class ApiFailure implements Exception {
  final String message;
  final int? statusCode;
  const ApiFailure(this.message, [this.statusCode]);

  factory ApiFailure.fromDio(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return const ApiFailure(
          'انتهت مهلة الاتصال، تحقق من الشبكة وحاول مجدداً');
    }
    if (e.type == DioExceptionType.connectionError) {
      return const ApiFailure('لا يوجد اتصال بالإنترنت');
    }
    final data = e.response?.data;
    if (data is Map && data['message'] is String) {
      return ApiFailure(data['message'] as String, e.response?.statusCode);
    }
    return ApiFailure(
      'حدث خطأ غير متوقع (${e.response?.statusCode ?? 'شبكة'})، حاول مجدداً',
      e.response?.statusCode,
    );
  }

  @override
  String toString() => message;
}
