import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';
import 'api_service.dart';
import 'models.dart';
import 'offline_cache.dart';

/// حالة المصادقة — JWT في flutter_secure_storage + المستخدم الحالي في الذاكرة.
class AuthState {
  final AppUser? user;
  final bool isGuest;
  final bool loading;
  const AuthState({this.user, this.isGuest = false, this.loading = false});
  bool get isLoggedIn => user != null;
  bool get canInteract => user != null; // الضيف يتصفح فقط
  AuthState copyWith({AppUser? user, bool? isGuest, bool? loading}) =>
      AuthState(
        user: user ?? this.user,
        isGuest: isGuest ?? this.isGuest,
        loading: loading ?? this.loading,
      );
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState(loading: true)) {
    _restore();
  }

  Future<void> _restore() async {
    try {
      final loggedIn = await ApiClient.instance.isLoggedIn;
      if (!loggedIn) {
        state = const AuthState(loading: false, isGuest: true);
        return;
      }
      // الاستعادة من الملف المحفوظ محلياً أولاً (لا تعتمد على
      // endpoint غير مذكور في العقد)، ثم تحديث اختياري من السيرفر.
      final stored = await ApiClient.instance.readUserProfile();
      AppUser? user;
      if (stored != null) {
        try {
          user = AppUser.fromJson(jsonDecode(stored) as Map<String, dynamic>);
        } catch (_) {}
      }
      try {
        final fresh = await ApiService.instance.me();
        user = fresh;
        await ApiClient.instance.saveUserProfile(jsonEncode(fresh.toJson()));
      } catch (_) {
        // /auth/me غير مضمون في العقد — الملف المحفوظ يكفي.
      }
      if (user == null) {
        state = const AuthState(loading: false, isGuest: true);
        return;
      }
      state = AuthState(user: user, loading: false);
    } catch (_) {
      state = const AuthState(loading: false, isGuest: true);
    }
  }

  Future<void> signInWithTokens(
      String access, String? refresh, AppUser user) async {
    await ApiClient.instance.saveTokens(access, refresh);
    await ApiClient.instance.saveUserProfile(jsonEncode(user.toJson()));
    state = AuthState(user: user, loading: false);
  }

  Future<void> continueAsGuest() async {
    state = const AuthState(isGuest: true, loading: false);
  }

  Future<void> updateUser(AppUser user) async {
    state = state.copyWith(user: user);
  }

  Future<void> signOut() async {
    await ApiClient.instance.clearTokens();
    await ApiClient.instance.clearUserProfile();
    await OfflineCache.instance.clear();
    state = const AuthState(isGuest: true, loading: false);
  }

  Future<void> deleteAccount() async {
    await ApiService.instance.deleteAccount();
    await ApiClient.instance.clearTokens();
    await ApiClient.instance.clearUserProfile();
    // حذف الحساب يمسح البيانات المحلية والتوكن نهائياً.
    await OfflineCache.instance.clear();
    state = const AuthState(isGuest: true, loading: false);
  }
}

final authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) => AuthNotifier());
