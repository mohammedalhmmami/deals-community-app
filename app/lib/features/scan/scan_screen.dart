import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// ماسح باركود/QR داخل المتجر: يقرأ الكود بالكاميرا، يبحث عنه عبر
/// GET /deals/by-barcode (أو مطابقة الكود في GET /deals)، ويفتح العرض.
/// إن لم يوجد عرض، يعرض الحالة مع زر بحث عن عروض مشابهة.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manualCtrl = TextEditingController();
  bool _busy = false;
  bool _torchOn = false;
  String? _lastCode;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup(String code) async {
    if (_busy || code.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _lastCode = code.trim();
      _error = null;
    });
    AppUtils.hapticSuccess();
    try {
      final deal = await ApiService.instance.dealByBarcode(code.trim());
      if (!mounted) return;
      setState(() => _busy = false);
      if (deal != null) {
        context.pushReplacement('/deals/${deal.id}');
      } else {
        await _showNoDeal(code.trim());
        if (mounted) setState(() => _busy = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _showNoDeal(String code) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.qr_code_2_outlined,
                size: 48, color: AppColors.gold),
            const SizedBox(height: 12),
            const Text(
              'لا عرض لهذا الكود',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: AppType.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'الكود "$code" غير مرتبط بأي عرض نشط حالياً.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(ctx).textTheme.bodySmall?.color),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                context.push('/search');
              },
              icon: const Icon(Icons.search),
              label: const Text('بحث عن عروض مشابهة'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('مسح كود آخر'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('مسح باركود / QR'),
        actions: [
          IconButton(
            icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off_outlined),
            tooltip: 'الفلاش',
            onPressed: () async {
              await _controller.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
          ),
          IconButton(
            icon: const Icon(Icons.flip_camera_ios_outlined),
            tooltip: 'تبديل الكاميرا',
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    final barcodes = capture.barcodes;
                    if (barcodes.isEmpty) return;
                    final value = barcodes.first.rawValue;
                    if (value != null && value.isNotEmpty) _lookup(value);
                  },
                  errorBuilder: (ctx, error, child) => ErrorState(
                    message:
                        'تعذّر الوصول للكاميرا — اسمح للتطبيق بالكاميرا من إعدادات الجهاز ثم أعد المحاولة',
                    onRetry: () => context.pop(),
                  ),
                ),
                // إطار المسح
                Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.gold, width: 3),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                ),
                if (_busy)
                  Container(
                    color: Colors.black45,
                    child: const Center(
                      child: CircularProgressIndicator(color: AppColors.gold),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            color: theme.colorScheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'وجّه الكاميرا نحو باركود المنتج أو QR العرض داخل المتجر',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.ruby)),
                ],
                if (_lastCode != null) ...[
                  const SizedBox(height: 8),
                  Text('آخر كود: $_lastCode',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12,
                          color: theme.textTheme.bodySmall?.color)),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          hintText: 'أو اكتب الكود يدوياً…',
                        ),
                        onSubmitted: _lookup,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => _lookup(_manualCtrl.text),
                      child: const Text('بحث'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
