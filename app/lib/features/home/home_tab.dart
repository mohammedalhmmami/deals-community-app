import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/location_service.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/category_chip.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// تبويب الرئيسية: TopBar مدينة/حي + جرس، chips تصنيفات،
/// carousel مميز auto-scroll، sort بار، قائمة عروض.
class HomeTabHost extends ConsumerStatefulWidget {
  const HomeTabHost({super.key});

  @override
  ConsumerState<HomeTabHost> createState() => _HomeTabHostState();
}

class _HomeTabHostState extends ConsumerState<HomeTabHost> {
  final _carouselCtrl = PageController(viewportFraction: 0.92);
  Timer? _autoScroll;
  int _carouselIndex = 0;

  @override
  void initState() {
    super.initState();
    _autoScroll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_carouselCtrl.hasClients) return;
      final featured = ref.read(featuredDealsProvider).valueOrNull;
      if (featured == null || featured.isEmpty) return;
      _carouselIndex = (_carouselIndex + 1) % featured.length;
      _carouselCtrl.animateToPage(
        _carouselIndex,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
    _initLocation();
  }

  Future<void> _initLocation() async {
    final state = await LocationService.instance.requestWhenInUse();
    ref.read(locationPermissionProvider.notifier).state = state;
    if (state == LocationPermissionState.granted ||
        state == LocationPermissionState.grantedWhileInUse) {
      final pos = await LocationService.instance.currentPosition();
      if (pos != null) {
        ref.read(userPositionProvider.notifier).state = pos;
        ref.read(dealsFilterProvider.notifier).update(
              (f) => f.copyWith(lat: pos.lat, lng: pos.lng),
            );
      }
    }
  }

  @override
  void dispose() {
    _autoScroll?.cancel();
    _carouselCtrl.dispose();
    super.dispose();
  }

  Future<void> _requireLogin() async {
    AppUtils.showSnack(context, 'سجّل دخولك أولاً لاستخدام هذه الميزة');
    context.push('/auth');
  }

  Future<void> _toggleSave(Deal deal) async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) return _requireLogin();
    try {
      await ApiService.instance.saveDeal(deal.id, !deal.saved);
      if (deal.saved) {
        await OfflineCache.instance.removeSavedDealId(deal.id);
      } else {
        // السيرفر يمنح +2 نقطة لأول حفظ (pointsService) — بلا منح محلي مكرر.
        await OfflineCache.instance.addSavedDealId(deal.id);
      }
      ref.invalidate(dealsProvider);
      ref.invalidate(savedDealsProvider);
      AppUtils.showSnack(context,
          deal.saved ? 'تمت الإزالة من المحفوظات' : 'تم الحفظ في محفظتك');
    } catch (e) {
      AppUtils.showSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _voteValid(Deal deal) async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) return _requireLogin();
    AppUtils.hapticSuccess();
    try {
      // السيرفر يمنح +5 نقاط لأول تصويت صحيح (pointsService).
      await ApiService.instance.vote(deal.id, 'valid');
      ref.invalidate(dealsProvider);
      AppUtils.showSnack(
          context, 'شكراً — تم تسجيل تصويتك بأن العرض فعّال');
    } catch (e) {
      AppUtils.showSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _toggleCompare(Deal deal) async {
    final ok =
        await ref.read(compareTrayProvider.notifier).toggle(deal.id);
    if (!mounted) return;
    if (!ok) {
      AppUtils.showSnack(context, 'المقارنة تتسع لـ 3 عروض كحد أقصى',
          isError: true);
      return;
    }
    final count = ref.read(compareTrayProvider).length;
    AppUtils.showSnack(
        context,
        ref.read(compareTrayProvider).contains(deal.id)
            ? 'أُضيف العرض للمقارنة ($count/3)'
            : 'أُزيل العرض من المقارنة');
  }

  void _openDeal(Deal deal) {
    ApiService.instance.track(deal.id, 'view').catchError((_) {});
    context.push('/deals/${deal.id}');
  }

  @override
  Widget build(BuildContext context) {
    final dealsAsync = ref.watch(dealsProvider);
    final featuredAsync = ref.watch(featuredDealsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final filter = ref.watch(dealsFilterProvider);
    final city = ref.watch(selectedCityProvider);
    final auth = ref.watch(authProvider);
    final theme = Theme.of(context);

    // وضع الأوفلاين: عند فشل التحميل مع وجود كاش، يعرض الكاش + بانر.
    dealsAsync.whenOrNull(
      error: (e, _) {
        final cached = ref.read(dealsFilterProvider);
        if (cached.cacheKey.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.read(offlineModeProvider.notifier).state = true;
          });
        }
      },
      data: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ref.read(offlineModeProvider.notifier).state = false;
        });
      },
    );

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(dealsProvider);
            ref.invalidate(featuredDealsProvider);
          },
          child: CustomScrollView(
            slivers: [
              // ── TopBar ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _showCityPicker,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  gradient: AppColors.emeraldGradient,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                ),
                                child: const Icon(Icons.location_on,
                                    size: 18, color: Colors.white),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      city?.nameAr ?? 'الرياض',
                                      style: theme.textTheme.titleMedium,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'اختر المدينة والحي',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down, size: 20),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => context.push('/scan'),
                        icon: const Icon(Icons.qr_code_scanner_outlined),
                        tooltip: 'مسح باركود / QR',
                      ),
                      Stack(
                        children: [
                          IconButton(
                            onPressed: () {
                              if (!auth.isLoggedIn) {
                                _requireLogin();
                                return;
                              }
                              context.push('/notifications');
                            },
                            icon: const Icon(Icons.notifications_outlined),
                            tooltip: 'الإشعارات',
                          ),
                          PositionedDirectional(
                            top: 8,
                            end: 8,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: AppColors.ruby,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              // ── شريط بحث ──
              SliverToBoxAdapter(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: InkWell(
                    onTap: () => context.go('/search'),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'ابحث عن عرض، متجر، حي، شارع…',
                            style: TextStyle(
                                color: theme.textTheme.bodySmall?.color),
                          ),
                          const Spacer(),
                          const Icon(Icons.tune, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // ── شبكة أيقونات التصنيفات (التصميم 8: متوسطة 60dp + تسمية) ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: categoriesAsync.when(
                    data: (cats) => CategoryIconGrid(
                      categories: cats,
                      selectedId: filter.categoryId,
                      onSelect: (id) => ref
                          .read(dealsFilterProvider.notifier)
                          .update((f) => f.copyWith(categoryId: id)),
                    ),
                    loading: () => const SizedBox(height: 120),
                    error: (_, __) => const SizedBox(height: 8),
                  ),
                ),
              ),
              // ── Carousel المميز ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: SectionHeader(title: 'عروض مميزة'),
                      ),
                      const SizedBox(height: 12),
                      featuredAsync.when(
                        data: (list) {
                          if (list.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16),
                              child: Text('لا عروض مميزة حالياً'),
                            );
                          }
                          return SizedBox(
                            height: 200,
                            child: PageView.builder(
                              controller: _carouselCtrl,
                              itemCount: list.length,
                              onPageChanged: (i) =>
                                  setState(() => _carouselIndex = i),
                              itemBuilder: (context, i) {
                                final d = list[i];
                                return Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 12),
                                  child: _FeaturedCard(
                                    deal: d,
                                    onTap: () => _openDeal(d),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                        loading: () => const SizedBox(
                          height: 200,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (_, __) => const SizedBox(height: 8),
                      ),
                    ],
                  ),
                ),
              ),
              // ── مخصّص لك + الأكثر رواجاً اليوم ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const SectionHeader(title: 'مخصّص لك'),
                            const Spacer(),
                            TextButton(
                              onPressed: () => context.push('/for-you'),
                              child: const Text('عرض الكل'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 290,
                        child: ref.watch(recommendedProvider).when(
                              data: (list) {
                                if (list.isEmpty) {
                                  return const Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 16),
                                    child: Text(
                                        'احفظ عروضاً أو صوّت عليها لتظهر توصيات مخصصة لك هنا'),
                                  );
                                }
                                return ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  itemCount: list.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (_, i) => SizedBox(
                                    width: 270,
                                    child: DealCard(
                                      deal: list[i],
                                      onTap: () => _openDeal(list[i]),
                                      onSave: () => _toggleSave(list[i]),
                                      onVoteValid: () => _voteValid(list[i]),
                                      onCompare: () => _toggleCompare(list[i]),
                                      inCompare: ref
                                          .watch(compareTrayProvider)
                                          .contains(list[i].id),
                                    ),
                                  ),
                                );
                              },
                              loading: () => const Center(
                                  child: CircularProgressIndicator()),
                              error: (_, __) => const SizedBox(height: 8),
                            ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Icon(Icons.local_fire_department_outlined,
                                color: AppColors.ruby, size: 20),
                            const SizedBox(width: 6),
                            Text('الأكثر رواجاً اليوم',
                                style: theme.textTheme.titleMedium),
                            const Spacer(),
                            TextButton(
                              onPressed: () => context.push('/for-you'),
                              child: const Text('الكل'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 120,
                        child: ref.watch(trendingProvider).when(
                              data: (list) {
                                if (list.isEmpty) return const SizedBox();
                                return ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  itemCount: list.length > 5 ? 5 : list.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (_, i) {
                                    final d = list[i];
                                    return InkWell(
                                      onTap: () => _openDeal(d),
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.md),
                                      child: Container(
                                        width: 200,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          gradient: AppColors.goldGradient,
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.md),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(
                                                    Icons
                                                        .local_fire_department,
                                                    size: 16,
                                                    color: Colors.white),
                                                const SizedBox(width: 4),
                                                Text('ترند #${i + 1}',
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            AppType.bold)),
                                                const Spacer(),
                                                Text('خصم ${d.discountPercentage}%',
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            AppType.bold)),
                                              ],
                                            ),
                                            const Spacer(),
                                            Text(
                                              d.titleAr,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: AppType.bold),
                                            ),
                                            Text(
                                              d.store?.nameAr ?? 'متجر',
                                              style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                              loading: () => const SizedBox(),
                              error: (_, __) => const SizedBox(),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Sort بار ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (key, label) in [
                          ('latest', 'الأحدث'),
                          ('discount', 'أعلى خصم'),
                          ('popular', 'الأكثر رواجاً اليوم'),
                          ('ending', 'ينتهي قريباً'),
                          ('nearest', 'الأقرب أولاً'),
                        ])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: filter.sort == key,
                              onSelected: (_) => ref
                                  .read(dealsFilterProvider.notifier)
                                  .update((f) => f.copyWith(sort: key)),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            label: const Text('ينتهي اليوم'),
                            selected: filter.endingToday,
                            onSelected: (v) => ref
                                .read(dealsFilterProvider.notifier)
                                .update((f) => f.copyWith(endingToday: v)),
                          ),
                        ),
                        if (ref.watch(compareTrayProvider).isNotEmpty)
                          Padding(
                            padding:
                                const EdgeInsetsDirectional.only(end: 8),
                            child: ActionChip(
                              avatar: const Icon(Icons.compare_arrows_outlined,
                                  size: 16),
                              label: Text(
                                  'قارن (${ref.watch(compareTrayProvider).length}/3)'),
                              onPressed: () => context.push('/compare'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // ── قائمة العروض ──
              dealsAsync.when(
                data: (list) {
                  if (list.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        icon: Icons.local_offer_outlined,
                        title: 'لا توجد عروض هنا بعد',
                        subtitle:
                            'جرّب توسيع نطاق البحث أو تغيير المدينة أو التصنيف',
                        actionLabel: 'توسيع نطاق البحث إلى 5 كم',
                        onAction: () => ref
                            .read(dealsFilterProvider.notifier)
                            .update((f) => f.copyWith(radius: 5000)),
                        secondaryLabel: 'إعادة تعيين الفلاتر',
                        onSecondary: () => ref
                            .read(dealsFilterProvider.notifier)
                            .state = const DealsFilter(),
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 16),
                      itemBuilder: (context, i) {
                        final d = list[i];
                        return DealCard(
                          deal: d,
                          onTap: () => _openDeal(d),
                          onSave: () => _toggleSave(d),
                          onVoteValid: () => _voteValid(d),
                          onCompare: () => _toggleCompare(d),
                          inCompare:
                              ref.watch(compareTrayProvider).contains(d.id),
                        );
                      },
                    ),
                  );
                },
                loading: () => const SliverFillRemaining(
                  child: DealListShimmer(),
                ),
                error: (e, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(
                    message: e.toString(),
                    onRetry: () => ref.invalidate(dealsProvider),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCityPicker() async {
    List<City> cities;
    try {
      cities = await ref.read(citiesProvider.future);
    } catch (_) {
      try {
        cities = await ApiService.instance.cities();
      } catch (_) {
        cities = <City>[];
      }
    }
    if (!mounted) return;
    if (cities.isEmpty) {
      AppUtils.showSnack(context, 'تعذر تحميل المدن — تحقق من الاتصال',
          isError: true);
      return;
    }
    final picked = await showModalBottomSheet<City>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.85,
        builder: (_, ctrl) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('اختر مدينتك',
                  style: TextStyle(fontSize: 18, fontWeight: AppType.bold)),
            ),
            Expanded(
              child: ListView.builder(
                controller: ctrl,
                itemCount: cities.length,
                itemBuilder: (_, i) {
                  final c = cities[i];
                  return ListTile(
                    leading: const Icon(Icons.location_city_outlined),
                    title: Text(c.nameAr),
                    subtitle: Text(c.nameEn),
                    trailing: ref.read(selectedCityProvider)?.id == c.id
                        ? const Icon(Icons.check, color: AppColors.emerald)
                        : null,
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      ref.read(selectedCityProvider.notifier).state = picked;
      ref.read(dealsFilterProvider.notifier).update(
            (f) =>
                f.copyWith(cityId: picked.id, lat: picked.lat, lng: picked.lng),
          );
    }
  }
}

/// بطاقة Carousel المميزة — صورة كاملة مع تدرج ونص فوقها.
class _FeaturedCard extends StatelessWidget {
  final Deal deal;
  final VoidCallback onTap;
  const _FeaturedCard({required this.deal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final imageUrl = deal.images.isNotEmpty ? deal.images.first : null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl != null)
              Image.network(imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      decoration: const BoxDecoration(
                          gradient: AppColors.emeraldGradient)))
            else
              Container(
                  decoration:
                      const BoxDecoration(gradient: AppColors.emeraldGradient)),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75)
                  ],
                ),
              ),
            ),
            PositionedDirectional(
              top: 12,
              start: 12,
              child: DiscountBadge(percent: deal.discountPercentage),
            ),
            PositionedDirectional(
              bottom: 12,
              start: 14,
              end: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    deal.store?.nameAr ?? 'متجر',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    deal.titleAr,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: AppType.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (deal.discountedPrice != null)
                    Text(
                      AppUtils.price(deal.discountedPrice),
                      style: const TextStyle(
                        color: AppColors.goldLight,
                        fontSize: 15,
                        fontWeight: AppType.black,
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
