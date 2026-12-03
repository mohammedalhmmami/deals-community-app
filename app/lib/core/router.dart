import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/features/auth/auth_screen.dart';
import 'package:deals_community/features/auth/otp_screen.dart';
import 'package:deals_community/features/collections/collections_screen.dart';
import 'package:deals_community/features/compare/compare_screen.dart';
import 'package:deals_community/features/deal_detail/deal_detail_screen.dart';
import 'package:deals_community/features/home/home_shell.dart';
import 'package:deals_community/features/home/home_tab.dart';
import 'package:deals_community/features/map/map_screen.dart';
import 'package:deals_community/features/points/points_screen.dart';
import 'package:deals_community/features/recommended/recommended_screen.dart';
import 'package:deals_community/features/scan/scan_screen.dart';
import 'package:deals_community/features/search/search_screen.dart';
import 'package:deals_community/features/store/store_screen.dart';
import 'package:deals_community/features/merchant/deal_wizard_screen.dart';
import 'package:deals_community/features/merchant/merchant_dashboard_screen.dart';
import 'package:deals_community/features/merchant/merchant_register_screen.dart';
import 'package:deals_community/features/notifications/notifications_screen.dart';
import 'package:deals_community/features/onboarding/onboarding_screen.dart';
import 'package:deals_community/features/profile/profile_screen.dart';
import 'auth_store.dart';

/// GoRouter مع Guards + refreshListenable:
/// - الراوتر يُبنى مرة واحدة ويُعاد تقييم الـ redirect عند تغيّر المصادقة
///   (لا إعادة بناء تُعيد التنقل للبداية بعد تسجيل الدخول).
/// - الضيف يدخل الرئيسية والخريطة والبحث والتفاصيل.
/// - التصويت/الحفظ/التعليق/التنبيهات/التاجر تتطلب تسجيل دخول
///   (تُفحص داخل الشاشات أيضاً وتعيد لشاشة الدخول).
/// جسر يعيد إشعار GoRouter عند كل تغيّر في حالة المصادقة.
class _AuthChangeNotifier extends ChangeNotifier {
  _AuthChangeNotifier(AuthNotifier notifier) {
    notifier.addListener((_) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.read(authProvider.notifier);
  // جسر Listenable: StateNotifier ليس Listenable، فنحوّل تغيّرات
  // المصادقة إلى إشعارات يعيد GoRouter تقييم الـ redirect عندها.
  final refresh = _AuthChangeNotifier(notifier);
  ref.onDispose(refresh.dispose);
  return GoRouter(
    initialLocation: '/onboarding',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      final loggedIn = auth.isLoggedIn;
      final loading = auth.loading;
      if (loading) return null;
      if (loc == '/onboarding') return null;
      if (loc == '/auth' || loc.startsWith('/auth/')) return null;
      if (loc == '/notifications' && !loggedIn) return '/auth';
      if (loc == '/merchant/register' && !loggedIn) return '/auth';
      if (loc == '/merchant/dashboard' && !loggedIn) return '/auth';
      if (loc == '/merchant/deal/new' && !loggedIn) return '/auth';
      if (loc.startsWith('/merchant/deal/') &&
          loc.endsWith('/edit') &&
          !loggedIn) {
        return '/auth';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (c, s) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        name: 'auth',
        builder: (c, s) => const AuthScreen(),
      ),
      GoRoute(
        path: '/auth/otp',
        name: 'otp',
        builder: (c, s) =>
            OtpScreen(phone: s.uri.queryParameters['phone'] ?? ''),
      ),
      ShellRoute(
        builder: (c, s, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            builder: (c, s) => const HomeTabHost(),
          ),
          GoRoute(
            path: '/map',
            name: 'map',
            builder: (c, s) => const MapTabHost(),
          ),
          GoRoute(
            path: '/search',
            name: 'search',
            builder: (c, s) => const SearchTabHost(),
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            builder: (c, s) => const ProfileScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (c, s) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/deals/:id',
        name: 'dealDetail',
        // انتقال ناعم: تلاشٍ + انزلاق خفيف (التصميم 8 — حركة دقيقة).
        pageBuilder: (c, s) => CustomTransitionPage(
          key: s.pageKey,
          child: DealDetailScreen(dealId: s.pathParameters['id']!),
          transitionsBuilder: (context, animation, secondary, child) {
            final curved =
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        ),
      ),
      GoRoute(
        path: '/for-you',
        name: 'forYou',
        builder: (c, s) => const RecommendedScreen(),
      ),
      GoRoute(
        path: '/scan',
        name: 'scan',
        builder: (c, s) => const ScanScreen(),
      ),
      GoRoute(
        path: '/collections',
        name: 'collections',
        builder: (c, s) => const CollectionsScreen(),
      ),
      GoRoute(
        path: '/collections/:id',
        name: 'collectionDetail',
        builder: (c, s) =>
            CollectionDetailScreen(collectionId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/points',
        name: 'points',
        builder: (c, s) => const PointsScreen(),
      ),
      GoRoute(
        path: '/stores/:id',
        name: 'store',
        builder: (c, s) => StoreScreen(
          storeId: s.pathParameters['id']!,
          storeName: s.uri.queryParameters['name'] ?? '',
        ),
      ),
      GoRoute(
        path: '/compare',
        name: 'compare',
        builder: (c, s) => const CompareScreen(),
      ),
      GoRoute(
        path: '/merchant/register',
        name: 'merchantRegister',
        builder: (c, s) => const MerchantRegisterScreen(),
      ),
      GoRoute(
        path: '/merchant/dashboard',
        name: 'merchantDashboard',
        builder: (c, s) => const MerchantDashboardScreen(),
      ),
      GoRoute(
        path: '/merchant/deal/new',
        name: 'dealWizard',
        builder: (c, s) => const DealWizardScreen(),
      ),
      GoRoute(
        path: '/merchant/deal/:id/edit',
        name: 'dealWizardEdit',
        builder: (c, s) => DealWizardScreen(dealId: s.pathParameters['id']),
      ),
    ],
    errorBuilder: (c, s) => Scaffold(
      appBar: AppBar(title: const Text('الصفحة غير موجودة')),
      body: Center(
        child: FilledButton(
          onPressed: () => c.go('/'),
          child: const Text('العودة للرئيسية'),
        ),
      ),
    ),
  );
});
