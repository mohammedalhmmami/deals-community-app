import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/features/merchant/views_chart.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// لوحة تحكم التاجر: KPI (مشاهدات، نسخ أكواد، نقرات خريطة، مصداقية)،
/// قائمة العروض النشطة مع إيقاف/استئناف/إنهاء/إعادة نشر، وترويج Geo-Push.
class MerchantDashboardScreen extends ConsumerStatefulWidget {
  const MerchantDashboardScreen({super.key});

  @override
  ConsumerState<MerchantDashboardScreen> createState() =>
      _MerchantDashboardScreenState();
}

class _MerchantDashboardScreenState
    extends ConsumerState<MerchantDashboardScreen> {
  late Future<Map<String, dynamic>> _dashFuture;
  late Future<List<Deal>> _dealsFuture;
  late Future<Map<String, dynamic>> _advancedFuture;

  @override
  void initState() {
    super.initState();
    _dashFuture = ApiService.instance.merchantDashboard();
    _dealsFuture = _loadMerchantDeals();
    _advancedFuture =
        ApiService.instance.merchantAdvanced().catchError((_) => <String, dynamic>{});
  }

  /// عروض التاجر من استجابة لوحة التحكم نفسها (deals/my_deals)؛
  /// وإن لم تتضمنها الاستجابة، نعود لـ GET /deals كبديل.
  Future<List<Deal>> _loadMerchantDeals() async {
    try {
      final dash = await ApiService.instance.merchantDashboard();
      final raw = dash['deals'] ?? dash['my_deals'];
      if (raw is List && raw.isNotEmpty) {
        return raw
            .map((e) => Deal.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return ApiService.instance.deals(limit: 50);
  }

  void _refresh() {
    setState(() {
      _dashFuture = ApiService.instance.merchantDashboard();
      _dealsFuture = _loadMerchantDeals();
      _advancedFuture =
          ApiService.instance.merchantAdvanced().catchError((_) => <String, dynamic>{});
    });
  }

  Future<void> _setStatus(Deal d, String status, String label) async {
    try {
      await ApiService.instance.updateDeal(d.id, {'status': status});
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم $label العرض');
      _refresh();
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _promote(Deal d) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('ترويج العرض',
                  style: TextStyle(fontSize: 17, fontWeight: AppType.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.star_outlined, color: AppColors.gold),
              title: const Text('تثبيت في carousel المميز — 24 ساعة'),
              subtitle: const Text('يظهر عرضك أعلى الرئيسية'),
              onTap: () => Navigator.pop(ctx, 'featured_pin'),
            ),
            ListTile(
              leading:
                  const Icon(Icons.radar_outlined, color: AppColors.emerald),
              title: const Text('Geo-Push رادار — 1 كم حول الفروع'),
              subtitle: const Text('تنبيه للمارّة القريبين من فروعك'),
              onTap: () => Navigator.pop(ctx, 'geo_push_boost'),
            ),
            ListTile(
              leading: const Icon(Icons.campaign_outlined,
                  color: AppColors.tealAccent),
              title: const Text('إرسال تنبيه تصنيف للمهتمين'),
              subtitle: const Text('Push لكل من يتابع هذا التصنيف'),
              onTap: () => Navigator.pop(ctx, 'category_push'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null) return;
    try {
      final res = await ApiService.instance.promoteDeal(d.id, {
        'package_type': choice,
        'duration_hours': choice == 'featured_pin' ? 24 : 72,
      });
      if (!mounted) return;
      AppUtils.showSnack(
          context, 'تم تفعيل الترويج: ${res['status'] ?? 'نشط'}');
      _refresh();
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة تحكم متجري'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            onPressed: _refresh,
            tooltip: 'تحديث',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/merchant/deal/new'),
        icon: const Icon(Icons.add_outlined),
        label: const Text('عرض جديد'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FutureBuilder<Map<String, dynamic>>(
              future: _dashFuture,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return ErrorState(
                    message: snap.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final d = snap.data ?? {};
                final kpis = [
                  (
                    'إجمالي المشاهدات',
                    '${d['total_views'] ?? 0}',
                    Icons.remove_red_eye_outlined,
                    AppColors.emerald
                  ),
                  (
                    'نسخ الأكواد',
                    '${d['total_code_copies'] ?? 0}',
                    Icons.copy_outlined,
                    AppColors.gold
                  ),
                  (
                    'نقرات الخريطة',
                    '${d['total_map_clicks'] ?? 0}',
                    Icons.navigation_outlined,
                    AppColors.tealAccent
                  ),
                  (
                    'المصداقية',
                    '${d['credibility_score'] ?? 5.0} / 5',
                    Icons.shield_outlined,
                    AppColors.ruby
                  ),
                ];
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.7,
                  ),
                  itemCount: kpis.length,
                  itemBuilder: (_, i) {
                    final (label, value, icon, color) = kpis[i];
                    return GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, color: color, size: 22),
                          const SizedBox(height: 6),
                          Text(value, style: theme.textTheme.headlineMedium),
                          Text(label,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textTheme.bodySmall?.color)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 20),
            FutureBuilder<Map<String, dynamic>>(
              future: _advancedFuture,
              builder: (context, asnap) {
                final advanced = asnap.data ?? {};
                return FutureBuilder<List<Deal>>(
                  future: _dealsFuture,
                  builder: (context, dsnap) {
                    final deals = dsnap.data ?? [];
                    return MerchantViewsChart(
                        advanced: advanced, deals: deals);
                  },
                );
              },
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text('عروضي النشطة', style: theme.textTheme.headlineMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => context.push('/merchant/deal/new'),
                  icon: const Icon(Icons.add_outlined, size: 16),
                  label: const Text('إضافة عرض'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FutureBuilder<List<Deal>>(
              future: _dealsFuture,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return ErrorState(
                    message: snap.error.toString(),
                    onRetry: _refresh,
                  );
                }
                final deals = snap.data ?? [];
                if (deals.isEmpty) {
                  return EmptyState(
                    icon: Icons.local_offer_outlined,
                    title: 'لا عروض بعد',
                    subtitle: 'أنشئ أول عرض لمتجرك خلال دقيقتين',
                    actionLabel: 'إنشاء عرض جديد',
                    onAction: () => context.push('/merchant/deal/new'),
                  );
                }
                return Column(
                  children: [
                    for (final d in deals)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            DealCard(
                              deal: d,
                              onTap: () => context.push('/deals/${d.id}'),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _setStatus(
                                      d,
                                      d.status == 'paused'
                                          ? 'active'
                                          : 'paused',
                                      d.status == 'paused'
                                          ? 'استئناف'
                                          : 'إيقاف مؤقت لـ',
                                    ),
                                    icon: Icon(
                                        d.status == 'paused'
                                            ? Icons.play_arrow_outlined
                                            : Icons.pause_outlined,
                                        size: 16),
                                    label: Text(d.status == 'paused'
                                        ? 'استئناف'
                                        : 'إيقاف مؤقت'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _setStatus(d, 'expired', 'إنهاء'),
                                    icon: const Icon(Icons.event_busy_outlined,
                                        size: 16),
                                    label: const Text('إنهاء العرض'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => _promote(d),
                                    icon: const Icon(
                                        Icons.rocket_launch_outlined,
                                        size: 16),
                                    label: const Text('ترويج'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}
