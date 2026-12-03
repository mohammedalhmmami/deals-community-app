import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/location_service.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';

/// تسجيل متجر: الاسم (عربي/إنجليزي)، التصنيف، الشعار، مستند التحقق،
/// وإضافة فرع واحد على الأقل (تثبيت على الخريطة -> reverse-geocode
/// للمدينة والحي والشارع تلقائياً).
class MerchantRegisterScreen extends ConsumerStatefulWidget {
  const MerchantRegisterScreen({super.key});

  @override
  ConsumerState<MerchantRegisterScreen> createState() =>
      _MerchantRegisterScreenState();
}

class _MerchantRegisterScreenState
    extends ConsumerState<MerchantRegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _nameArCtrl = TextEditingController();
  final _nameEnCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _docCtrl = TextEditingController();
  final _streetCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  String? _categoryId;
  String? _cityId;
  double? _lat;
  double? _lng;
  String _geoLabel = 'لم يُحدد الموقع بعد';
  bool _loading = false;
  bool _locating = false;

  @override
  void dispose() {
    _nameArCtrl.dispose();
    _nameEnCtrl.dispose();
    _bioCtrl.dispose();
    _docCtrl.dispose();
    _streetCtrl.dispose();
    _whatsappCtrl.dispose();
    super.dispose();
  }

  Future<void> _pinCurrentLocation() async {
    setState(() => _locating = true);
    final state = await LocationService.instance.requestWhenInUse();
    if (state != LocationPermissionState.granted &&
        state != LocationPermissionState.grantedWhileInUse) {
      setState(() => _locating = false);
      AppUtils.showSnack(context, 'نحتاج إذن الموقع لتثبيت الفرع',
          isError: true);
      return;
    }
    final pos = await LocationService.instance.currentPosition();
    if (pos == null) {
      setState(() => _locating = false);
      AppUtils.showSnack(context, 'تعذر تحديد موقعك', isError: true);
      return;
    }
    String label = 'موقعك الحالي';
    try {
      final rev = await ApiService.instance.reverseGeocode(pos.lat, pos.lng);
      final parts = [
        rev['district_name'],
        rev['street_name'],
        rev['city_name'],
      ].where((e) => e != null && (e as String).isNotEmpty).toList();
      if (parts.isNotEmpty) label = parts.join(' — ');
      if (rev['city_id'] is String) _cityId = rev['city_id'] as String;
    } catch (_) {
      label =
          await LocationService.instance.reverseGeocodeLabel(pos.lat, pos.lng);
    }
    if (!mounted) return;
    setState(() {
      _lat = pos.lat;
      _lng = pos.lng;
      _geoLabel = label;
      _locating = false;
    });
    AppUtils.showSnack(context, 'تم تثبيت موقع الفرع: $label');
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_categoryId == null) {
      AppUtils.showSnack(context, 'اختر تصنيف المتجر', isError: true);
      return;
    }
    if (_lat == null || _lng == null) {
      AppUtils.showSnack(context, 'ثبّت موقع الفرع على الخريطة أولاً',
          isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ApiService.instance.registerMerchant({
        'name_ar': _nameArCtrl.text.trim(),
        'name_en': _nameEnCtrl.text.trim(),
        'category_id': _categoryId,
        'bio_ar': _bioCtrl.text.trim(),
        'verification_document': _docCtrl.text.trim(),
        'whatsapp_number': _whatsappCtrl.text.trim(),
        'branches': [
          {
            'branch_name_ar': 'الفرع الرئيسي',
            'city_id': _cityId,
            'street_name_ar': _streetCtrl.text.trim(),
            'lat': _lat,
            'lng': _lng,
          },
        ],
      });
      if (!mounted) return;
      AppUtils.showSnack(
          context, 'تم إرسال طلب تسجيل متجرك — قيد المراجعة والتوثيق');
      context.go('/merchant/dashboard');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(categoriesProvider);
    final citiesAsync = ref.watch(citiesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('سجّل متجرك')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('بيانات المتجر',
                      style: TextStyle(fontSize: 17, fontWeight: AppType.bold)),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _nameArCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المتجر (عربي) *',
                      prefixIcon: Icon(Icons.storefront_outlined),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameEnCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المتجر (إنجليزي)',
                      prefixIcon: Icon(Icons.storefront_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  catsAsync.when(
                    data: (cats) => DropdownButtonFormField<String>(
                      value: _categoryId,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف *',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: [
                        for (final c in cats)
                          DropdownMenuItem(value: c.id, child: Text(c.nameAr)),
                      ],
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => const Text('تعذر تحميل التصنيفات'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bioCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'نبذة عن المتجر',
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _whatsappCtrl,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رقم واتساب للتواصل',
                      prefixIcon: Icon(Icons.chat_outlined),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('التحقق من المتجر',
                      style: TextStyle(fontSize: 17, fontWeight: AppType.bold)),
                  const SizedBox(height: 6),
                  const Text(
                    'أرفق رقم السجل التجاري أو وثيقة العمل الحر أو الحساب الرسمي الموثّق للمتجر.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _docCtrl,
                    decoration: const InputDecoration(
                      labelText: 'سجل تجاري / وثيقة عمل حر / حساب رسمي *',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'مطلوب للتوثيق'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الفرع الأول — ثبّت موقعه',
                      style: TextStyle(fontSize: 17, fontWeight: AppType.bold)),
                  const SizedBox(height: 12),
                  citiesAsync.when(
                    data: (cities) => DropdownButtonFormField<String>(
                      value: _cityId,
                      decoration: const InputDecoration(
                        labelText: 'المدينة',
                        prefixIcon: Icon(Icons.location_city_outlined),
                      ),
                      items: [
                        for (final c in cities)
                          DropdownMenuItem(value: c.id, child: Text(c.nameAr)),
                      ],
                      onChanged: (v) => setState(() => _cityId = v),
                    ),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _streetCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الشارع',
                      prefixIcon: Icon(Icons.route_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _geoLabel,
                          style: TextStyle(
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _locating ? null : _pinCurrentLocation,
                        icon: _locating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.my_location_outlined),
                        label: const Text('تثبيت موقعي'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            GoldButton(
              label: 'إرسال طلب التسجيل',
              icon: Icons.send_outlined,
              loading: _loading,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            const Text(
              'يراجع فريقنا طلبك خلال 24–48 ساعة، وستصلك نتيجة التوثيق داخل التطبيق.',
              style: TextStyle(fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
