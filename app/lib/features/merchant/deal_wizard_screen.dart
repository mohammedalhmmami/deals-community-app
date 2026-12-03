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

/// معالج إنشاء/تعديل عرض — خطوتان:
/// 1) البيانات والأسعار (حساب % تلقائي، ومنع سعر مخفّض >= الأصلي).
/// 2) النوع والفروع والتواريخ والكود.
/// النشر عبر POST /merchants/deals (أو PATCH للتعديل) فيظهر العرض
/// في القائمة مباشرة بعد النشر.
class DealWizardScreen extends ConsumerStatefulWidget {
  final String? dealId; // null = إنشاء جديد
  const DealWizardScreen({super.key, this.dealId});

  @override
  ConsumerState<DealWizardScreen> createState() => _DealWizardScreenState();
}

class _DealWizardScreenState extends ConsumerState<DealWizardScreen> {
  int _step = 0;
  bool _loading = false;

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _termsCtrl = TextEditingController();
  final _originalCtrl = TextEditingController();
  final _discountedCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();

  String? _categoryId;
  String _dealType = 'in_store';
  bool _allBranches = true;
  DateTime _startsAt = DateTime.now();
  DateTime _expiresAt = DateTime.now().add(const Duration(days: 7));
  int _discountPercent = 0;

  bool get _isEdit => widget.dealId != null;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _termsCtrl.dispose();
    _originalCtrl.dispose();
    _discountedCtrl.dispose();
    _codeCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  void _recalcPercent() {
    final orig = double.tryParse(_originalCtrl.text);
    final disc = double.tryParse(_discountedCtrl.text);
    setState(() {
      if (orig != null && orig > 0 && disc != null && disc < orig) {
        _discountPercent = ((1 - disc / orig) * 100).round();
      } else {
        _discountPercent = 0;
      }
    });
  }

  String? _validatePrices() {
    final orig = double.tryParse(_originalCtrl.text);
    final disc = double.tryParse(_discountedCtrl.text);
    if (orig == null || orig <= 0) return 'أدخل السعر الأصلي الصحيح';
    if (disc == null || disc <= 0) return 'أدخل السعر بعد الخصم';
    if (disc >= orig) {
      return 'السعر بعد الخصم يجب أن يكون أقل من السعر الأصلي — الخصم الوهمي مرفوض';
    }
    return null;
  }

  bool _validateStep0() {
    if (_titleCtrl.text.trim().isEmpty) {
      AppUtils.showSnack(context, 'أدخل عنوان العرض', isError: true);
      return false;
    }
    if (_categoryId == null) {
      AppUtils.showSnack(context, 'اختر تصنيف العرض', isError: true);
      return false;
    }
    final err = _validatePrices();
    if (err != null) {
      AppUtils.showSnack(context, err, isError: true);
      return false;
    }
    return true;
  }

  void _generateCode() {
    final now = DateTime.now().millisecondsSinceEpoch % 100000;
    setState(() {
      _codeCtrl.text = 'DEAL$now';
    });
    AppUtils.showSnack(context, 'تم توليد كود ترويجي: ${_codeCtrl.text}');
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final date = await showDatePicker(
      context: context,
      initialDate: isStart ? _startsAt : _expiresAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(isStart ? _startsAt : _expiresAt),
    );
    if (time == null) return;
    final dt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isStart) {
        _startsAt = dt;
      } else {
        _expiresAt = dt;
      }
    });
  }

  Future<void> _publish() async {
    if (_expiresAt.isBefore(_startsAt)) {
      AppUtils.showSnack(context, 'تاريخ الانتهاء يجب أن يكون بعد تاريخ البدء',
          isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final payload = {
        'title_ar': _titleCtrl.text.trim(),
        'description_ar': _descCtrl.text.trim(),
        'terms_ar': _termsCtrl.text.trim(),
        'category_id': _categoryId,
        'deal_type': _dealType,
        'original_price': double.parse(_originalCtrl.text),
        'discounted_price': double.parse(_discountedCtrl.text),
        'discount_percentage': _discountPercent,
        'promo_code':
            _codeCtrl.text.trim().isEmpty ? null : _codeCtrl.text.trim(),
        'qr_barcode_value':
            _codeCtrl.text.trim().isEmpty ? null : _codeCtrl.text.trim(),
        'external_url':
            _urlCtrl.text.trim().isEmpty ? null : _urlCtrl.text.trim(),
        'applies_to_all_branches': _allBranches,
        'starts_at': _startsAt.toIso8601String(),
        'expires_at': _expiresAt.toIso8601String(),
        'status': 'pending_review',
      };
      Deal deal;
      if (_isEdit) {
        deal = await ApiService.instance.updateDeal(widget.dealId!, payload);
      } else {
        deal = await ApiService.instance.createDeal(payload);
      }
      if (!mounted) return;
      ref.invalidate(dealsProvider);
      AppUtils.showSnack(
        context,
        _isEdit
            ? 'تم حفظ تعديلات العرض'
            : 'تم نشر عرضك — أُرسل للمراجعة وسيظهر في القائمة فور اعتماده',
      );
      context.go('/deals/${deal.id}');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل العرض' : 'إنشاء عرض جديد'),
      ),
      body: Stepper(
        currentStep: _step,
        onStepTapped: (i) {
          if (i == 1 && !_validateStep0()) return;
          setState(() => _step = i);
        },
        controlsBuilder: (context, details) {
          final isLast = _step == 1;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                Expanded(
                  child: GoldButton(
                    label: isLast
                        ? (_isEdit ? 'حفظ التعديلات' : 'نشر العرض')
                        : 'التالي',
                    icon: isLast
                        ? Icons.publish_outlined
                        : Icons.arrow_back_ios_new,
                    loading: _loading,
                    onPressed: () {
                      if (isLast) {
                        _publish();
                      } else {
                        if (_validateStep0()) {
                          setState(() => _step = 1);
                        }
                      }
                    },
                  ),
                ),
                if (_step == 1) ...[
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => setState(() => _step = 0),
                    child: const Text('رجوع'),
                  ),
                ],
              ],
            ),
          );
        },
        steps: [
          Step(
            title: const Text('البيانات والأسعار'),
            isActive: _step >= 0,
            state: _step > 0 ? StepState.complete : StepState.indexed,
            content: Column(
              children: [
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'عنوان العرض *',
                    hintText: 'مثال: خصم على جميع العطور',
                    prefixIcon: Icon(Icons.title_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'وصف العرض *',
                    prefixIcon: Icon(Icons.description_outlined),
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _originalCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'السعر الأصلي (ر.س) *',
                          prefixIcon: Icon(Icons.money_outlined),
                        ),
                        onChanged: (_) => _recalcPercent(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _discountedCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'السعر بعد الخصم (ر.س) *',
                          prefixIcon: Icon(Icons.price_check_outlined),
                        ),
                        onChanged: (_) => _recalcPercent(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // نسبة الخصم المحسوبة تلقائياً.
                GlassCard(
                  child: Row(
                    children: [
                      const Icon(Icons.percent_outlined, color: AppColors.ruby),
                      const SizedBox(width: 10),
                      const Text('نسبة الخصم المحسوبة تلقائياً',
                          style: TextStyle(fontWeight: AppType.semibold)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: _discountPercent > 0
                              ? AppColors.discountGradient
                              : null,
                          color: _discountPercent > 0
                              ? null
                              : Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '$_discountPercent%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: AppType.black,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _termsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'الشروط والأحكام (سطر لكل شرط)',
                    hintText: 'يسري في المتجر فقط\nلا يشمل العروض الأخرى',
                    prefixIcon: Icon(Icons.rule_outlined),
                  ),
                ),
              ],
            ),
          ),
          Step(
            title: const Text('النوع والفروع والتواريخ'),
            isActive: _step >= 1,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('نوع العرض',
                    style: TextStyle(fontWeight: AppType.semibold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'in_store', label: Text('في المتجر')),
                    ButtonSegment(value: 'online', label: Text('أونلاين')),
                    ButtonSegment(value: 'both', label: Text('كلاهما')),
                  ],
                  selected: {_dealType},
                  onSelectionChanged: (s) =>
                      setState(() => _dealType = s.first),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('يسري على جميع الفروع'),
                  subtitle:
                      const Text('أوقفها لاختيار فروع محددة من لوحة التحكم'),
                  value: _allBranches,
                  onChanged: (v) => setState(() => _allBranches = v),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'كود الخصم (اختياري)',
                          prefixIcon: Icon(Icons.discount_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _generateCode,
                      icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
                      label: const Text('توليد'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _urlCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'رابط المتجر (للعروض الأونلاين)',
                    prefixIcon: Icon(Icons.link_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined,
                      color: AppColors.emerald),
                  title: const Text('يبدأ في'),
                  subtitle: Text(
                      '${_startsAt.year}/${_startsAt.month}/${_startsAt.day} — ${_startsAt.hour.toString().padLeft(2, '0')}:${_startsAt.minute.toString().padLeft(2, '0')}'),
                  trailing: TextButton(
                    onPressed: () => _pickDateTime(isStart: true),
                    child: const Text('تغيير'),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_busy_outlined,
                      color: AppColors.ruby),
                  title: const Text('ينتهي في'),
                  subtitle: Text(
                      '${_expiresAt.year}/${_expiresAt.month}/${_expiresAt.day} — ${_expiresAt.hour.toString().padLeft(2, '0')}:${_expiresAt.minute.toString().padLeft(2, '0')}'),
                  trailing: TextButton(
                    onPressed: () => _pickDateTime(isStart: false),
                    child: const Text('تغيير'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
