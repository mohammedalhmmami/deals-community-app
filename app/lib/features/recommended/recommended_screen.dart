import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// «مخصّص لك» + «الأكثر رواجاً اليوم» — توصيات مبنية على اهتمامات
/// المستخدم الفعلية (تصنيفات محفوظاته ومتاجره) ورواج حقيقي من السيرفر.
class RecommendedScreen extends ConsumerWidget {
  const RecommendedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recommendedAsync = ref.watch(recommendedProvider);
    final trendingAsync = ref.watch(trendingProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('مخصّص لك'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'تحديث',
            onPressed: () {
              ref.invalidate(recommendedProvider);
              ref.invalidate(trendingProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(recommendedProvider);
          ref.invalidate(trendingProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('اختيارات تناسب ذوقك',
                style: theme.textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'بناءً على تصنيفات عروضك المحفوظة والمتاجر التي تتابعها',
              style: TextStyle(
                  fontSize: 13, color: theme.textTheme.bodySmall?.color),
            ),
            const SizedBox(height: 12),
            recommendedAsync.when(
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.auto_awesome_outlined,
                    title: 'لا توصيات بعد',
                    subtitle:
                        'احفظ بعض العروض أو صوّت عليها وستظهر توصيات مخصصة لك هنا',
                  );
                }
                return SizedBox(
                  height: 300,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => SizedBox(
                      width: 280,
                      child: DealCard(
                        deal: list[i],
                        onTap: () {
                          ApiService.instance
                              .track(list[i].id, 'view')
                              .catchError((_) {});
                          context.push('/deals/${list[i].id}');
                        },
                      ),
                    ),
                  ),
                );
              },
              loading: () =>
                  const SizedBox(height: 300, child: DealListShimmer()),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(recommendedProvider),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Icon(Icons.local_fire_department_outlined,
                    color: AppColors.ruby),
                const SizedBox(width: 6),
                Text('الأكثر رواجاً اليوم', style: theme.textTheme.headlineMedium),
              ],
            ),
            const SizedBox(height: 4),
            Text('مرتبة حسب المشاهدات وأصوات المجتمع ونسخ الأكواد',
                style: TextStyle(
                    fontSize: 13, color: theme.textTheme.bodySmall?.color)),
            const SizedBox(height: 12),
            trendingAsync.when(
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.trending_up_outlined,
                    title: 'لا عروض رائجة حالياً',
                    subtitle: 'عُد لاحقاً لترى ما يتداوله المجتمع',
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < list.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Stack(
                          children: [
                            DealCard(
                              deal: list[i],
                              onTap: () {
                                ApiService.instance
                                    .track(list[i].id, 'view')
                                    .catchError((_) {});
                                context.push('/deals/${list[i].id}');
                              },
                            ),
                            PositionedDirectional(
                              top: 12,
                              end: 12,
                              child: _TrendBadge(rank: i + 1),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
              loading: () => const DealListShimmer(),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(trendingProvider),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شارة ترند: #1 ذهبية، #2 فضية، #3 برونزية، والباقي زمردية.
class _TrendBadge extends StatelessWidget {
  final int rank;
  const _TrendBadge({required this.rank});
  @override
  Widget build(BuildContext context) {
    final color = switch (rank) {
      1 => AppColors.gold,
      2 => const Color(0xFF9AA5B1),
      3 => const Color(0xFFB87333),
      _ => AppColors.emerald,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: AppShadows.soft(Colors.black),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_fire_department,
              size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            'ترند #$rank',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: AppType.bold),
          ),
        ],
      ),
    );
  }
}
