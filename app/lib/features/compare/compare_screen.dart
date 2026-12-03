import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// مقارنة عروض جنباً إلى جنب (حتى 3 عروض): سعر، خصم، مسافة،
/// مصداقية، أصوات، تاريخ انتهاء — مع تمييز الأفضل في كل صف.
class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  late Future<List<Deal>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Deal>> _load() async {
    final ids = ref.read(compareTrayProvider);
    return ApiService.instance.compareDeals(ids);
  }

  void _refresh() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    final tray = ref.watch(compareTrayProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('مقارنة العروض'),
        actions: [
          if (tray.isNotEmpty)
            TextButton(
              onPressed: () async {
                await ref.read(compareTrayProvider.notifier).clear();
                _refresh();
              },
              child: const Text('مسح الكل'),
            ),
        ],
      ),
      body: tray.isEmpty
          ? EmptyState(
              icon: Icons.compare_arrows_outlined,
              title: 'لا عروض للمقارنة',
              subtitle:
                  'من أي بطاقة عرض اضغط «قارن» واختر حتى 3 عروض لتقارن بينها هنا',
              actionLabel: 'استكشف العروض',
              onAction: () => context.go('/'),
            )
          : FutureBuilder<List<Deal>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return ErrorState(
                      message: snap.error.toString(), onRetry: _refresh);
                }
                final deals = snap.data ?? [];
                if (deals.isEmpty) {
                  return const EmptyState(
                    icon: Icons.compare_arrows_outlined,
                    title: 'تعذّر تحميل العروض',
                    subtitle: 'تحقق من الاتصال وحاول مجدداً',
                  );
                }
                final bestDiscount =
                    deals.map((d) => d.discountPercentage).reduce((a, b) => a > b ? a : b);
                final bestPrice = deals
                    .where((d) => d.discountedPrice != null)
                    .map((d) => d.discountedPrice!)
                    .fold<double?>(null, (a, b) => a == null || b < a ? b : a);
                final bestTrust =
                    deals.map((d) => d.trustRatio).reduce((a, b) => a > b ? a : b);
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // بطاقات العروض جنباً إلى جنب
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final d in deals)
                              SizedBox(
                                width: 220,
                                child: _CompareHead(
                                  deal: d,
                                  onOpen: () => context.push('/deals/${d.id}'),
                                  onRemove: () async {
                                    await ref
                                        .read(compareTrayProvider.notifier)
                                        .toggle(d.id);
                                    _refresh();
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _row('الخصم', deals,
                          (d) => 'خصم ${d.discountPercentage}%',
                          highlight: (d) =>
                              d.discountPercentage == bestDiscount),
                      _row('السعر بعد الخصم', deals,
                          (d) => AppUtils.price(d.discountedPrice),
                          highlight: (d) =>
                              d.discountedPrice != null &&
                              d.discountedPrice == bestPrice),
                      _row('السعر قبل الخصم', deals,
                          (d) => AppUtils.price(d.originalPrice)),
                      _row('المسافة', deals,
                          (d) => d.distanceMeters != null
                              ? d.distanceText()
                              : '—'),
                      _row('مصداقية المجتمع', deals,
                          (d) => '${(d.trustRatio * 100).round()}% فعّال',
                          highlight: (d) => d.trustRatio == bestTrust),
                      _row('الأصوات', deals,
                          (d) => '👍 ${d.validVotes} • 👎 ${d.expiredVotes}'),
                      _row('ينتهي', deals, (d) {
                        if (d.expiresAt == null) return '—';
                        final diff = d.expiresAt!.difference(DateTime.now());
                        if (diff.isNegative) return 'منتهي';
                        if (diff.inDays > 0) return 'بعد ${diff.inDays} يوم';
                        return 'بعد ${diff.inHours} ساعة';
                      }),
                      _row('نوع العرض', deals, (d) {
                        return switch (d.dealType) {
                          'online' => 'أونلاين',
                          'both' => 'متجر + أونلاين',
                          _ => 'في المتجر',
                        };
                      }),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => context.push(
                              '/deals/${deals.first.id}'),
                          icon: const Icon(Icons.local_offer_outlined),
                          label: const Text('فتح أفضل عرض'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _row(String label, List<Deal> deals, String Function(Deal) value,
      {bool Function(Deal)? highlight}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 12, fontWeight: AppType.bold, color: AppColors.gold)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final d in deals)
                    Container(
                      width: 200,
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Row(
                        children: [
                          if (highlight != null && highlight(d))
                            const Icon(Icons.emoji_events_outlined,
                                size: 16, color: AppColors.gold),
                          if (highlight != null && highlight(d))
                            const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              value(d),
                              style: TextStyle(
                                fontWeight: highlight != null && highlight(d)
                                    ? AppType.bold
                                    : AppType.regular,
                                color: highlight != null && highlight(d)
                                    ? AppColors.emerald
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompareHead extends StatelessWidget {
  final Deal deal;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  const _CompareHead(
      {required this.deal, required this.onOpen, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final imageUrl = deal.images.isNotEmpty ? deal.images.first : null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.lg)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: imageUrl != null
                    ? Image.network(imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                            decoration: const BoxDecoration(
                                gradient: AppColors.emeraldGradient)))
                    : Container(
                        decoration: const BoxDecoration(
                            gradient: AppColors.emeraldGradient),
                        child: const Icon(Icons.local_offer_outlined,
                            color: Colors.white54, size: 40)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(deal.store?.nameAr ?? 'متجر',
                      style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(deal.titleAr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: AppType.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onOpen,
                          child: const Text('التفاصيل'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'إزالة من المقارنة',
                        onPressed: onRemove,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
