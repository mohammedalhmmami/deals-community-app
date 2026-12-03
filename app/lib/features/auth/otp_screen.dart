import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';

/// شاشة رمز OTP — 6 خانات، عدّاد إعادة إرسال، تحقق عبر POST /auth/otp/verify.
class OtpScreen extends ConsumerStatefulWidget {
  final String phone;
  const OtpScreen({super.key, required this.phone});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  int _resendIn = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_resendIn > 0 && mounted) setState(() => _resendIn--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _ctrl.text.trim();
    if (code.length != 6) {
      AppUtils.showSnack(context, 'أدخل الرمز المكوّن من 6 أرقام',
          isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final (access, refresh, user) =
          await ApiService.instance.verifyOtp(widget.phone, code);
      await ref
          .read(authProvider.notifier)
          .signInWithTokens(access, refresh, user);
      if (!mounted) return;
      AppUtils.showSnack(context, 'أهلاً بك، ${user.fullName}');
      context.go('/');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (_resendIn > 0) return;
    try {
      await ApiService.instance.sendOtp(widget.phone);
      setState(() => _resendIn = 60);
      AppUtils.showSnack(context, 'تم إرسال رمز جديد');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رمز التحقق')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassCard(
              child: Column(
                children: [
                  const Icon(Icons.sms_outlined,
                      size: 48, color: AppColors.emerald),
                  const SizedBox(height: 16),
                  const Text('أدخل رمز التحقق',
                      style: TextStyle(fontSize: 20, fontWeight: AppType.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'أرسلنا رمزاً من 6 أرقام إلى ${widget.phone}',
                    style: TextStyle(
                        color: Theme.of(context).textTheme.bodySmall?.color),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _ctrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 28,
                        fontWeight: AppType.bold,
                        letterSpacing: 8),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: '• • • • • •',
                    ),
                    onSubmitted: (_) => _verify(),
                  ),
                  const SizedBox(height: 20),
                  GoldButton(
                    label: 'تأكيد',
                    loading: _loading,
                    onPressed: _verify,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextButton(
              onPressed: _resendIn == 0 ? _resend : null,
              child: Text(_resendIn > 0
                  ? 'إعادة إرسال الرمز بعد $_resendIn ثانية'
                  : 'إعادة إرسال الرمز'),
            ),
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('تغيير رقم الجوال'),
            ),
          ],
        ),
      ),
    );
  }
}
