import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/geofence_service.dart';
import 'package:deals_community/core/location_service.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// تبويب "بالقرب مني" (التبويب الثاني — أيقونة رادار):
/// خريطة تفاعلية (flutter_map) في الأعلى + قائمة في الأسفل.
/// - نقطة زرقاء لموقع المستخدم.
/// - Pins ملوّنة حسب التصنيف مكتوب عليها نسبة الخصم (مثلاً 50%)،
///   مع تجميع (clustering) عند التصغير.
/// - الضغط على pin يبرز بطاقة مصغرة: المحل + الخصم + المسافة +
///   زرا "التفاصيل" و"انطلق للموقع".
/// - القائمة السفلية Bottom Sheet قابل للسحب، مرتبة من الأقرب للأبعد،
///   كل صف: شعار المحل، اسمه، الخصم، المسافة، الحي والشارع، وزر تفاصيل.
/// - فلاتر مسافة تعمل فعلاً عبر GET /deals/nearby مع lat/lng/radius.
/// - Toggle "تنبيهات ذكية بالقرب مني" أعلى الخريطة، يطلب إذن Always
///   فقط عند تفعيله.
/// - حالات: رفض الإذن (اختيار مدينة/حي يدوياً)، لا عروض في النطاق
///   (زر "توسيع إلى 5 كم")، أوفلاين (آخر قائمة محفوظة).
class MapTabHost extends ConsumerStatefulWidget {
  const MapTabHost({super.key});

  @override
  ConsumerState<MapTabHost> createState() => _MapTabHostState();
}

class _MapTabHostState extends ConsumerState<MapTabHost> {
  final _mapCtrl = MapController();
  int _radius = 5000;
  String _radiusLabel = '5كم';
  Deal? _selected;
  bool _loading = true;
  bool _offline = false;
  String? _error;
  List<Deal> _deals = [];
  LatLng _center = const LatLng(24.7136, 46.6753);
  bool _smartAlertsOn = false;

  static const _radiusOptions = [
    (500, '500م'),
    (2000, '2كم'),
    (5000, '5كم'),
    (2000, 'كامل الحي'),
    (15000, 'كامل المدينة'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _cacheKey => 'nearby_$_radius';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _offline = false;
    });
    try {
      final pos = await LocationService.instance.currentPosition();
      final lat = pos?.lat ?? 24.7136;
      final lng = pos?.lng ?? 46.6753;
      _center = LatLng(lat, lng);
      final deals = await ApiService.instance.nearbyDeals(
        lat: lat,
        lng: lng,
        radius: _radius,
      );
      // مرتبة من الأقرب للأبعد.
      deals.sort((a, b) => (a.distanceMeters ?? double.infinity)
          .compareTo(b.distanceMeters ?? double.infinity));
      await OfflineCache.instance.cacheDeals(_cacheKey, deals);
      if (!mounted) return;
      setState(() {
        _deals = deals;
        _loading = false;
      });
      ref.read(offlineModeProvider.notifier).state = false;
      _mapCtrl.move(_center, 14);
    } catch (e) {
      // أوفلاين: آخر قائمة محفوظة بدل الخطأ.
      final cached = OfflineCache.instance.cachedDeals(_cacheKey);
      if (!mounted) return;
      if (cached.isNotEmpty) {
        cached.sort((a, b) => (a.distanceMeters ?? double.infinity)
            .compareTo(b.distanceMeters ?? double.infinity));
        setState(() {
          _deals = cached;
          _loading = false;
          _offline = true;
        });
        ref.read(offlineModeProvider.notifier).state = true;
      } else {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  void _setRadius(int meters, String label) {
    setState(() {
      _radius = meters;
      _radiusLabel = label;
      _selected = null;
    });
    _load();
  }

  Future<void> _toggleSmartAlerts(bool value) async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) {
      AppUtils.showSnack(context, 'سجّل دخولك أولاً لتفعيل التنبيهات الذكية');
      context.push('/auth');
      return;
    }
    if (value) {
      // إذن Always يُطلب فقط هنا — عند التفعيل الصريح.
      final ok = await GeofenceService.instance.startSmartAlerts();
      if (!ok) {
        if (!mounted) return;
        AppUtils.showSnack(
          context,
          'نحتاج إذن "الموقع دائماً" للتنبيه عند المرور — فعّله من الإعدادات',
          isError: true,
        );
        await LocationService.instance.openAppSettings();
        return;
      }
      try {
        await ApiService.instance.updateNotificationSettings({
          'geo_alerts_enabled': true,
          'geo_radius_meters': _radius,
        });
      } catch (_) {}
      ref.read(geofenceRunningProvider.notifier).state = true;
      AppUtils.showSnack(context, 'تم تفعيل التنبيهات الذكية عند المرور');
    } else {
      await GeofenceService.instance.stopSmartAlerts();
      try {
        await ApiService.instance.updateNotificationSettings({
          'geo_alerts_enabled': false,
        });
      } catch (_) {}
      ref.read(geofenceRunningProvider.notifier).state = false;
      AppUtils.showSnack(context, 'تم إيقاف التنبيهات الذكية');
    }
    if (mounted) setState(() => _smartAlertsOn = value);
  }

  /// تجميع بسيط: عروض متقاربة جداً (نفس الموقع تقريباً) تُدمج
  /// في pin واحد يعرض عددها. يستخدم إحداثيات حقيقية من /deals/nearby
  /// (lat/lng)؛ العروض بلا إحداثيات لا تظهر على الخريطة (تظهر في القائمة).
  List<_Cluster> _cluster(List<Deal> deals) {
    final clusters = <_Cluster>[];
    for (final d in deals) {
      if (d.lat == null || d.lng == null) continue;
      final pos = LatLng(d.lat!, d.lng!);
      _Cluster? hit;
      for (final c in clusters) {
        if ((c.center.latitude - pos.latitude).abs() < 0.004 &&
            (c.center.longitude - pos.longitude).abs() < 0.004) {
          hit = c;
          break;
        }
      }
      if (hit == null) {
        clusters.add(_Cluster(pos, [d]));
      } else {
        hit.deals.add(d);
      }
    }
    return clusters;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final perm = ref.watch(locationPermissionProvider);
    final clusters = _cluster(_deals);

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 14,
              onTap: (_, __) => setState(() => _selected = null),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.deals.community',
              ),
              MarkerLayer(
                markers: [
                  // نقطة زرقاء لموقع المستخدم + هالة دقة.
                  Marker(
                    point: _center,
                    width: 72,
                    height: 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E88E5),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.blue.withValues(alpha: 0.5),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final c in clusters)
                    Marker(
                      point: c.center,
                      width: 72,
                      height: 72,
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _selected = c.deals.first);
                          if (c.deals.length > 1) {
                            _mapCtrl.move(c.center, 16);
                          }
                        },
                        child: Center(child: _DealPin(deals: c.deals)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          // ── فلاتر المسافة + toggle التنبيهات الذكية أعلى الخريطة ──
          PositionedDirectional(
            top: 12,
            start: 12,
            end: 12,
            child: SafeArea(
              child: Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (meters, label) in _radiusOptions)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: FilterChip(
                              label: Text(label),
                              selected:
                                  _radiusLabel == label && _radius == meters,
                              onSelected: (_) => _setRadius(meters, label),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color:
                            theme.colorScheme.surface.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        boxShadow: AppShadows.soft(Colors.black),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.notifications_active_outlined,
                              size: 18, color: AppColors.emerald),
                          const SizedBox(width: 8),
                          const Text('تنبيهات ذكية بالقرب مني',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: AppType.semibold)),
                          const SizedBox(width: 6),
                          Switch(
                            value: _smartAlertsOn,
                            onChanged: _toggleSmartAlerts,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null && !_loading)
            Center(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: AppRadius.rLg,
                ),
                child: ErrorState(
                  message: _error!,
                  onRetry: _load,
                ),
              ),
            ),
          if (perm == LocationPermissionState.deniedForever && !_loading)
            Positioned.fill(
              child: Container(
                color: theme.scaffoldBackgroundColor.withValues(alpha: 0.92),
                child: PermissionDeniedState(
                  onChooseManually: () => context.go('/'),
                  onOpenSettings: () =>
                      LocationService.instance.openAppSettings(),
                ),
              ),
            ),
          // ── Bottom Sheet قابل للسحب ──
          DraggableScrollableSheet(
            initialChildSize: 0.34,
            minChildSize: 0.18,
            maxChildSize: 0.88,
            builder: (context, scrollCtrl) {
              if (_selected != null) {
                final d = _selected!;
                return Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(28)),
                    boxShadow: AppShadows.lifted(Colors.black),
                  ),
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _grabber(),
                      const SizedBox(height: 12),
                      // بطاقة مصغرة: المحل + الخصم + المسافة + زرا التفاصيل/انطلق.
                      _MiniDealCard(deal: d),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => context.push('/deals/${d.id}'),
                              icon: const Icon(Icons.info_outline),
                              label: const Text('التفاصيل'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  await ApiService.instance
                                      .track(d.id, 'map_click');
                                } catch (_) {}
                                final uri = Uri.parse(
                                    'https://www.google.com/maps/dir/?api=1&destination=${d.lat ?? _center.latitude},${d.lng ?? _center.longitude}');
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri,
                                      mode: LaunchMode.externalApplication);
                                } else {
                                  if (context.mounted) {
                                    AppUtils.showSnack(
                                        context, 'تعذر فتح تطبيق الخرائط',
                                        isError: true);
                                  }
                                }
                              },
                              icon: const Icon(Icons.navigation_outlined),
                              label: const Text('انطلق للموقع'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => setState(() => _selected = null),
                        child: const Text('عرض كل العروض القريبة'),
                      ),
                    ],
                  ),
                );
              }
              return Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: AppShadows.lifted(Colors.black),
                ),
                child: CustomScrollView(
                  controller: scrollCtrl,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Column(
                          children: [
                            _grabber(),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Text(
                                  'أقرب العروض إليك',
                                  style: theme.textTheme.headlineMedium,
                                ),
                                const Spacer(),
                                Text(
                                  _offline
                                      ? '${_deals.length} عرض (محفوظ أوفلاين)'
                                      : '${_deals.length} عرض',
                                  style: TextStyle(
                                      color: theme.textTheme.bodySmall?.color),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.sort_outlined,
                                    size: 14,
                                    color: theme.textTheme.bodySmall?.color),
                                const SizedBox(width: 4),
                                Text('مرتبة من الأقرب للأبعد',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            theme.textTheme.bodySmall?.color)),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                    if (!_loading && _deals.isEmpty && _error == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.location_searching_outlined,
                          title: 'لا عروض في هذا النطاق',
                          subtitle:
                              'لا توجد عروض ضمن $_radiusLabel حول موقعك حالياً',
                          actionLabel: 'توسيع إلى 5 كم',
                          onAction: () => _setRadius(5000, '5كم'),
                          secondaryLabel: 'تغيير المدينة يدوياً',
                          onSecondary: () => context.go('/'),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        sliver: SliverList.separated(
                          itemCount: _deals.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final d = _deals[i];
                            return _NearbyDealRow(
                              deal: d,
                              onTap: () => setState(() => _selected = d),
                              onDetails: () => context.push('/deals/${d.id}'),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _grabber() => Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.grey,
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

class _Cluster {
  final LatLng center;
  final List<Deal> deals;
  _Cluster(this.center, this.deals);
}

/// Pin ملوّن حسب التصنيف مكتوب عليه نسبة الخصم (مثلاً 50%).
class _DealPin extends StatelessWidget {
  final List<Deal> deals;
  const _DealPin({required this.deals});

  @override
  Widget build(BuildContext context) {
    final first = deals.first;
    final color = AppColors.categoryColor(first.categoryId);
    final label = deals.length > 1
        ? '${deals.length} عروض'
        : '${first.discountPercentage}%';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: AppShadows.lifted(Colors.black),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: AppType.bold,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// صف مدمج في القائمة السفلية: شعار المحل، اسمه، الخصم، المسافة،
/// الحي والشارع، وزر تفاصيل.
class _NearbyDealRow extends StatelessWidget {
  final Deal deal;
  final VoidCallback onTap;
  final VoidCallback onDetails;
  const _NearbyDealRow({
    required this.deal,
    required this.onTap,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink2 =
        isDark ? AppColors.darkInkSecondary : AppColors.lightInkSecondary;
    final store = deal.store;
    return GlassCard(
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.categoryColor(deal.categoryId),
            backgroundImage:
                store?.logoUrl != null ? NetworkImage(store!.logoUrl!) : null,
            child: store?.logoUrl == null
                ? Text(
                    store?.nameAr.isNotEmpty == true ? store!.nameAr[0] : 'م',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: AppType.bold),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  store?.nameAr ?? 'متجر',
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  deal.titleAr,
                  style: TextStyle(fontSize: 12, color: ink2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 13, color: ink2),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        [
                          if (deal.districtName != null) deal.districtName,
                          if (deal.streetName != null) deal.streetName,
                        ].where((e) => e != null).join(' — '),
                        style: TextStyle(fontSize: 11, color: ink2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: AppColors.discountGradient,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '${deal.discountPercentage}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: AppType.bold,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.near_me_outlined,
                      size: 13, color: AppColors.emerald),
                  const SizedBox(width: 2),
                  Text(
                    deal.distanceText(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: AppType.bold,
                      color: AppColors.emerald,
                    ),
                  ),
                ],
              ),
            ],
          ),
          IconButton(
            onPressed: onDetails,
            icon: const Icon(Icons.arrow_back_ios_new, size: 16),
            tooltip: 'التفاصيل',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

/// بطاقة مصغرة عند الضغط على pin: المحل + الخصم + المسافة.
class _MiniDealCard extends StatelessWidget {
  final Deal deal;
  const _MiniDealCard({required this.deal});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = deal.store;
    return GlassCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.categoryColor(deal.categoryId),
            backgroundImage:
                store?.logoUrl != null ? NetworkImage(store!.logoUrl!) : null,
            child: store?.logoUrl == null
                ? Text(
                    store?.nameAr.isNotEmpty == true ? store!.nameAr[0] : 'م',
                    style: const TextStyle(color: Colors.white),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        store?.nameAr ?? 'متجر',
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (store?.verified == true) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 15),
                    ],
                  ],
                ),
                Text(
                  deal.titleAr,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    if (deal.distanceMeters != null) deal.distanceText(),
                    if (deal.districtName != null) deal.districtName,
                  ].join(' • '),
                  style: TextStyle(
                      fontSize: 12, color: theme.textTheme.bodySmall?.color),
                ),
              ],
            ),
          ),
          DiscountBadge(percent: deal.discountPercentage),
        ],
      ),
    );
  }
}
