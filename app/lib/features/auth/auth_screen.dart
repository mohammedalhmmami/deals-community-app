import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';

/// المصادقة: OTP هاتف، بريد/كلمة مرور، Apple/Google، وضيف.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _emailMode = false;
  bool _loading = false;
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 9) {
      AppUtils.showSnack(context, 'أدخل رقم جوال سعودي صحيح (05xxxxxxxx)',
          isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ApiService.instance.sendOtp(phone);
      if (!mounted) return;
      context.push('/auth/otp?phone=${Uri.encodeComponent(phone)}');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _emailLogin() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (!email.contains('@') || pass.length < 6) {
      AppUtils.showSnack(context, 'أدخل بريداً صحيحاً وكلمة مرور 6 أحرف فأكثر',
          isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final (access, refresh, user) =
          await ApiService.instance.emailLogin(email, pass);
      await ref
          .read(authProvider.notifier)
          .signInWithTokens(access, refresh, user);
      if (!mounted) return;
      context.go('/');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// تسجيل دخول حقيقي عبر Apple / Google:
  /// نحصل على idToken من المزوّد ثم نرسله لـ POST /auth/social
  /// فيستبدله الباكند بـ JWT خاص بالتطبيق يُحفظ في Secure Storage.
  Future<void> _social(String provider) async {
    setState(() => _loading = true);
    try {
      String? idToken;
      if (provider == 'apple') {
        final credential = await SignInWithApple.getAppleIDCredential(
          scopes: [
            AppleIDAuthorizationScopes.email,
            AppleIDAuthorizationScopes.fullName,
          ],
        );
        idToken = credential.identityToken;
      } else {
        final account = await GoogleSignIn().signIn();
        if (account == null) return; // ألغى المستخدم النافذة
        final googleAuth = await account.authentication;
        idToken = googleAuth.idToken;
      }
      if (idToken == null || idToken.isEmpty) {
        throw const ApiFailure('تعذر الحصول على رمز التحقق من المزوّد');
      }
      final (access, refresh, user) =
          await ApiService.instance.socialLogin(provider, idToken);
      await ref
          .read(authProvider.notifier)
          .signInWithTokens(access, refresh, user);
      if (!mounted) return;
      context.go('/');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } catch (_) {
      AppUtils.showSnack(
        context,
        provider == 'apple'
            ? 'تعذر تسجيل الدخول عبر Apple — تأكد من تفعيل Sign in with Apple'
            : 'تعذر تسجيل الدخول عبر Google — تأكد من إعداد OAuth',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _guest() async {
    await ref.read(authProvider.notifier).continueAsGuest();
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.goldGradient,
                      boxShadow: AppShadows.glowGold,
                    ),
                    child: const Icon(Icons.local_offer,
                        size: 44, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'مجتمع التخفيضات والعروض',
                  style: TextStyle(
                    fontFamily: AppType.displayFamily,
                    fontSize: 26,
                    fontWeight: AppType.black,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'عروض حقيقية موثّقة من مجتمعك، حولك أينما كنت',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _ModeTab(
                              label: 'جوال',
                              selected: !_emailMode,
                              onTap: () => setState(() => _emailMode = false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _ModeTab(
                              label: 'بريد إلكتروني',
                              selected: _emailMode,
                              onTap: () => setState(() => _emailMode = true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (!_emailMode) ...[
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'رقم الجوال',
                            hintText: '05xxxxxxxx',
                            prefixIcon: Icon(Icons.phone_android_outlined),
                          ),
                        ),
                        const SizedBox(height: 16),
                        GoldButton(
                          label: 'إرسال رمز التحقق',
                          icon: Icons.sms_outlined,
                          loading: _loading,
                          onPressed: _sendOtp,
                        ),
                      ] else ...[
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'كلمة المرور',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                        ),
                        const SizedBox(height: 16),
                        GoldButton(
                          label: 'تسجيل الدخول',
                          icon: Icons.login_outlined,
                          loading: _loading,
                          onPressed: _emailLogin,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(child: Divider(color: Colors.white24)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('أو تابع عبر',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: Colors.white70)),
                    ),
                    const Expanded(child: Divider(color: Colors.white24)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _SocialButton(
                        label: 'Apple',
                        icon: Icons.apple,
                        onTap: () => _social('apple'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SocialButton(
                        label: 'Google',
                        icon: Icons.g_mobiledata,
                        onTap: () => _social('google'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: _guest,
                  child: const Text('تصفح كضيف',
                      style: TextStyle(color: Colors.white, fontSize: 15)),
                ),
                const SizedBox(height: 8),
                const Text(
                  'بالمتابعة أنت توافق على شروط الاستخدام وسياسة الخصوصية. '
                  'يمكنك حذف حسابك وبياناتك نهائياً من داخل التطبيق في أي وقت.',
                  style: TextStyle(
                      color: Colors.white54, fontSize: 11, height: 1.6),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ModeTab(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.emerald : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontWeight: AppType.semibold,
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _SocialButton(
      {required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: Colors.white),
      label: Text(label, style: const TextStyle(color: Colors.white)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Colors.white38),
        padding: const EdgeInsets.symmetric(vertical: 13),
      ),
    );
  }
}
