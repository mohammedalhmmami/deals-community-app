import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/category_chip.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// تبويب "استكشف": بحث فوري + اقتراحات + سجل + كلمات رائجة +
/// فلاتر modal (مدينة/تصنيف/نوع/سلايدر خصم 10–90%/موثق فقط) +
/// مدير تنبيهات ذكية CRUD.
class SearchTabHost extends ConsumerStatefulWidget {
  const SearchTabHost({super.key});

  @override
  ConsumerState<SearchTabHost> createState() => _SearchTabHostState();
}

class _SearchTabHostState extends ConsumerState<SearchTabHost> {
  final _searchCtrl = TextEditingController();
  final _recent = <String>[];
  Timer? _debounce;
  List<Deal> _results = [];
  bool _searching = false;
  bool _searched = false;
  String? _error;

  static const _trending = [
    'آيفون',
    'عطور',
    'مطاعم',
    'قهوة مختصة',
    'أحذية رياضية',
    'ساعات'
  ];

  // حالة الفلاتر
  String? _cityId;
  String? _categoryId;
  String _dealType = 'all'; // all | in_store | online
  double _minDiscount = 10;
  bool _verifiedOnly = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// بحث فوري مع debounce (300ms) — والفلاتر وحدها تكفي للبحث
  /// (استعلام فارغ = تصفح بالفلاتر فقط عبر GET /deals).
  Future<void> _search([String? query]) async {
    final q = (query ?? _searchCtrl.text).trim();
    if (q.isNotEmpty && !_recent.contains(q)) {
      setState(() => _recent.insert(0, q));
      if (_recent.length > 8) _recent.removeLast();
    }
    setState(() {
      _searching = true;
      _searched = true;
      _error = null;
    });
    try {
      final deals = await ApiService.instance.deals(
        search: q,
        cityId: _cityId,
        categoryId: _categoryId,
        minDiscount: _minDiscount.round(),
      );
      if (!mounted) return;
      setState(() {
        _results = deals
            .where((d) =>
                (_dealType == 'all' ||
                    d.dealType == _dealType ||
                    d.dealType == 'both') &&
                (!_verifiedOnly || d.store?.verified == true))
            .toList();
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openFilters() async {
    final cities =
        await ref.read(citiesProvider.future).catchError((_) => <City>[]);
    final categories = await ref
        .read(categoriesProvider.future)
        .catchError((_) => <Category>[]);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.9,
          builder: (_, ctrl) => SingleChildScrollView(
            controller: ctrl,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text('الفلاتر',
                        style:
                            TextStyle(fontSize: 19, fontWeight: AppType.bold)),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        setSheet(() {
                          _cityId = null;
                          _categoryId = null;
                          _dealType = 'all';
                          _minDiscount = 10;
                          _verifiedOnly = false;
                        });
                      },
                      child: const Text('إعادة تعيين'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('المدينة',
                    style: TextStyle(fontWeight: AppType.semibold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('كل المدن'),
                      selected: _cityId == null,
                      onSelected: (_) => setSheet(() => _cityId = null),
                    ),
                    for (final c in cities)
                      ChoiceChip(
                        label: Text(c.nameAr),
                        selected: _cityId == c.id,
                        onSelected: (_) => setSheet(() => _cityId = c.id),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('التصنيف',
                    style: TextStyle(fontWeight: AppType.semibold)),
                const SizedBox(height: 8),
                CategoryIconGrid(
                  categories: categories,
                  selectedId: _categoryId,
                  onSelect: (id) => setSheet(() => _categoryId = id),
                ),
                const SizedBox(height: 20),
                const Text('نوع العرض',
                    style: TextStyle(fontWeight: AppType.semibold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('الكل')),
                    ButtonSegment(value: 'in_store', label: Text('في المتجر')),
                    ButtonSegment(value: 'online', label: Text('أونلاين')),
                  ],
                  selected: {_dealType},
                  onSelectionChanged: (s) =>
                      setSheet(() => _dealType = s.first),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text('أدنى نسبة خصم',
                        style: TextStyle(fontWeight: AppType.semibold)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        gradient: AppColors.discountGradient,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text('${_minDiscount.round()}%+',
                          style: const TextStyle(
                              color: Colors.white, fontWeight: AppType.bold)),
                    ),
                  ],
                ),
                Slider(
                  value: _minDiscount,
                  min: 10,
                  max: 90,
                  divisions: 8,
                  label: '${_minDiscount.round()}%',
                  onChanged: (v) => setSheet(() => _minDiscount = v),
                ),
                SwitchListTile(
                  title: const Text('المتاجر الموثّقة فقط'),
                  value: _verifiedOnly,
                  onChanged: (v) => setSheet(() => _verifiedOnly = v),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: GoldButton(
                    label: 'تطبيق الفلاتر',
                    icon: Icons.check_outlined,
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {});
                      _search();
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAlertsManager() async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) {
      AppUtils.showSnack(context, 'سجّل دخولك أولاً لإدارة التنبيهات الذكية');
      context.push('/auth');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const AlertsManagerSheet(),
    );
    if (mounted) ref.invalidate(alertsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('استكشف والتنبيهات'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_active_outlined),
            tooltip: 'تنبيهاتي الذكية',
            onPressed: _openAlertsManager,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    onChanged: (v) {
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 350),
                        () {
                          if (v.trim().length >= 2 || v.trim().isEmpty) {
                            _search(v);
                          }
                        },
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'ابحث عن عرض، متجر، حي، شارع…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _results = [];
                                  _searched = false;
                                });
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () => context.push('/scan'),
                  icon: const Icon(Icons.qr_code_scanner_outlined),
                  tooltip: 'مسح باركود / QR',
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _openFilters,
                  icon: const Icon(Icons.tune),
                  tooltip: 'الفلاتر',
                ),
              ],
            ),
          ),
          Expanded(
            child: _searching
                ? const DealListShimmer()
                : _error != null
                    ? ErrorState(message: _error!, onRetry: _search)
                    : !_searched
                        ? _buildDiscovery(theme)
                        : _results.isEmpty
                            ? EmptyState(
                                icon: Icons.search_off_outlined,
                                title: 'لا نتائج مطابقة',
                                subtitle: 'جرّب كلمة مختلفة أو خفّف الفلاتر',
                                actionLabel: 'مسح الفلاتر',
                                onAction: () {
                                  setState(() {
                                    _cityId = null;
                                    _categoryId = null;
                                    _dealType = 'all';
                                    _minDiscount = 10;
                                    _verifiedOnly = false;
                                  });
                                  _search();
                                },
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: _results.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 16),
                                itemBuilder: (_, i) {
                                  final d = _results[i];
                                  return DealCard(
                                    deal: d,
                                    onTap: () => context.push('/deals/${d.id}'),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscovery(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_recent.isNotEmpty) ...[
          Row(
            children: [
              const Text('عمليات بحث سابقة',
                  style: TextStyle(fontSize: 16, fontWeight: AppType.bold)),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _recent.clear()),
                child: const Text('مسح السجل'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in _recent)
                ActionChip(
                  avatar: const Icon(Icons.history, size: 16),
                  label: Text(q),
                  onPressed: () {
                    _searchCtrl.text = q;
                    _search(q);
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        const Text('كلمات رائجة',
            style: TextStyle(fontSize: 16, fontWeight: AppType.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in _trending)
              ActionChip(
                avatar: const Icon(Icons.trending_up,
                    size: 16, color: AppColors.ruby),
                label: Text(q),
                onPressed: () {
                  _searchCtrl.text = q;
                  _search(q);
                },
              ),
          ],
        ),
        const SizedBox(height: 24),
        GlassCard(
          onTap: _openAlertsManager,
          child: const Row(
            children: [
              Icon(Icons.notifications_active_outlined,
                  color: AppColors.gold, size: 32),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تنبيهات ذكية',
                        style: TextStyle(fontWeight: AppType.bold)),
                    Text(
                      'أنشئ قاعدة: كلمة أو متجر أو تصنيف + نسبة خصم — وننبّهك عند توفرها',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_back_ios_new, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}

/// مدير التنبيهات الذكية — CRUD كامل عبر /alerts.
class AlertsManagerSheet extends ConsumerStatefulWidget {
  const AlertsManagerSheet({super.key});

  @override
  ConsumerState<AlertsManagerSheet> createState() => _AlertsManagerSheetState();
}

class _AlertsManagerSheetState extends ConsumerState<AlertsManagerSheet> {
  final _keywordCtrl = TextEditingController();
  double _minDiscount = 20;
  String _type = 'keyword';

  @override
  void dispose() {
    _keywordCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final keyword = _keywordCtrl.text.trim();
    if (_type == 'keyword' && keyword.isEmpty) {
      AppUtils.showSnack(context, 'أدخل الكلمة المفتاحية', isError: true);
      return;
    }
    try {
      await ApiService.instance.createAlert(
        SmartAlert(
          id: '',
          alertType: _type,
          keyword: _type == 'keyword' ? keyword : null,
          minDiscount: _minDiscount.round(),
        ),
      );
      _keywordCtrl.clear();
      ref.invalidate(alertsProvider);
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم إنشاء التنبيه الذكي');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _delete(SmartAlert a) async {
    try {
      await ApiService.instance.deleteAlert(a.id);
      ref.invalidate(alertsProvider);
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم حذف التنبيه');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alertsAsync = ref.watch(alertsProvider);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.92,
      builder: (_, ctrl) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: ListView(
          controller: ctrl,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('تنبيهاتي الذكية',
                style: TextStyle(fontSize: 19, fontWeight: AppType.bold)),
            const SizedBox(height: 6),
            const Text(
              'مثال: نبّهني عند أي عرض يطابق كلمة «آيفون» بخصم 20% فأكثر.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'keyword', label: Text('كلمة')),
                ButtonSegment(value: 'store', label: Text('متجر')),
                ButtonSegment(value: 'category', label: Text('تصنيف')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 12),
            if (_type == 'keyword')
              TextField(
                controller: _keywordCtrl,
                decoration: const InputDecoration(
                  labelText: 'الكلمة المفتاحية',
                  hintText: 'مثال: آيفون، عطور، قهوة…',
                  prefixIcon: Icon(Icons.tag_outlined),
                ),
              ),
            if (_type != 'keyword')
              Text(
                _type == 'store'
                    ? 'اختر المتجر من نتائج البحث ثم فعّل «تابع المتجر» ليصلك تنبيه عروضه.'
                    : 'اختر التصنيف من فلاتر البحث وسيُنشأ تنبيه لعروضه الجديدة.',
                style: const TextStyle(fontSize: 13),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('أدنى نسبة خصم'),
                const Spacer(),
                Text('${_minDiscount.round()}%+',
                    style: const TextStyle(fontWeight: AppType.bold)),
              ],
            ),
            Slider(
              value: _minDiscount,
              min: 10,
              max: 90,
              divisions: 8,
              onChanged: (v) => setState(() => _minDiscount = v),
            ),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: 'إنشاء التنبيه',
                icon: Icons.add_alert_outlined,
                onPressed: _create,
              ),
            ),
            const SizedBox(height: 20),
            const Text('تنبيهاتي الحالية',
                style: TextStyle(fontSize: 16, fontWeight: AppType.bold)),
            const SizedBox(height: 8),
            alertsAsync.when(
              data: (list) {
                if (list.isEmpty) {
                  return const Text('لا تنبيهات بعد — أنشئ أول تنبيه أعلاه.');
                }
                return Column(
                  children: [
                    for (final a in list)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            a.alertType == 'keyword'
                                ? Icons.tag_outlined
                                : a.alertType == 'store'
                                    ? Icons.storefront_outlined
                                    : Icons.category_outlined,
                            color: AppColors.emerald,
                          ),
                          title: Text(
                            a.keyword ??
                                (a.alertType == 'store'
                                    ? 'تنبيه متجر'
                                    : 'تنبيه تصنيف'),
                          ),
                          subtitle: Text(
                              'خصم ${a.minDiscount ?? 10}% فأكثر • ${a.isActive ? 'مفعّل' : 'متوقف'}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: AppColors.ruby),
                            onPressed: () => _delete(a),
                            tooltip: 'حذف التنبيه',
                          ),
                        ),
                      ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('تعذر تحميل التنبيهات: $e'),
            ),
          ],
        ),
      ),
    );
  }
}
