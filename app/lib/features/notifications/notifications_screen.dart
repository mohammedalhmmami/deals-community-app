import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';
import 'package:deals_community/features/search/search_screen.dart';

/// شاشة الإشعارات — تُفتح من جرس الرئيسية.
/// تعرض تنبيهات المستخدم الذكية من GET /alerts (حذف حقيقي عبر
/// DELETE /alerts/:id) + ملخص إعدادات الإشعارات الجغرافية من
/// GET /users/notification-settings مع تبديل فعلي عبر PATCH.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _geoOn = false;
  bool _loadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final s = await ApiService.instance.notificationSettings();
      if (!mounted) return;
      setState(() {
        _geoOn = s['geo_alerts_enabled'] == true;
        _loadingSettings = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingSettings = false);
    }
  }

  Future<void> _deleteAlert(SmartAlert a) async {
    try {
      await ApiService.instance.deleteAlert(a.id);
      ref.invalidate(alertsProvider);
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم حذف التنبيه');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _openAlertsManager() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const AlertsManagerSheet(),
    );
    ref.invalidate(alertsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final alertsAsync = ref.watch(alertsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات والتنبيهات')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(alertsProvider);
          await _loadSettings();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ملخص إعدادات التنبيهات الجغرافية.
            GlassCard(
              child: _loadingSettings
                  ? const Center(child: CircularProgressIndicator())
                  : Row(
                      children: [
                        const Icon(Icons.radar_outlined,
                            color: AppColors.emerald, size: 28),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('التنبيهات الذكية عند المرور',
                                  style: TextStyle(fontWeight: AppType.bold)),
                              Text(
                                'تنبيه عند مرورك قرب عرض يطابق اهتماماتك',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _geoOn,
                          onChanged: (v) async {
                            setState(() => _geoOn = v);
                            try {
                              await ApiService.instance
                                  .updateNotificationSettings(
                                      {'geo_alerts_enabled': v});
                            } on ApiFailure catch (e) {
                              setState(() => _geoOn = !v);
                              if (mounted) {
                                AppUtils.showSnack(context, e.message,
                                    isError: true);
                              }
                            }
                          },
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text('تنبيهاتي الذكية', style: theme.textTheme.headlineMedium),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _openAlertsManager,
                  icon: const Icon(Icons.add_alert_outlined, size: 16),
                  label: const Text('إنشاء تنبيه'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            alertsAsync.when(
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.notifications_off_outlined,
                    title: 'لا تنبيهات بعد',
                    subtitle:
                        'أنشئ تنبيهاً ذكياً بكلمة أو متجر أو تصنيف وسننبّهك عند توفر عرض مطابق',
                    actionLabel: 'إنشاء أول تنبيه',
                    onAction: _openAlertsManager,
                  );
                }
                return Column(
                  children: [
                    for (final a in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassCard(
                          child: Row(
                            children: [
                              Icon(
                                a.alertType == 'keyword'
                                    ? Icons.tag_outlined
                                    : a.alertType == 'store'
                                        ? Icons.storefront_outlined
                                        : Icons.category_outlined,
                                color: AppColors.emerald,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      a.keyword ??
                                          (a.alertType == 'store'
                                              ? 'تنبيه متجر'
                                              : 'تنبيه تصنيف'),
                                      style: const TextStyle(
                                          fontWeight: AppType.semibold),
                                    ),
                                    Text(
                                      'خصم ${a.minDiscount ?? 10}% فأكثر • ${a.isActive ? 'مفعّل' : 'متوقف'}',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color:
                                              theme.textTheme.bodySmall?.color),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: AppColors.ruby),
                                onPressed: () => _deleteAlert(a),
                                tooltip: 'حذف التنبيه',
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(alertsProvider),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => context.push('/map'),
              icon: const Icon(Icons.map_outlined),
              label: const Text('فتح خريطة العروض القريبة'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
