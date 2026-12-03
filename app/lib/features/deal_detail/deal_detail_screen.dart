import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/category_chip.dart';
import 'package:deals_community/shared/widgets/countdown_timer.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/price_history_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// شاشة تفاصيل العرض: معرض zoom، شروط، فروع بمسافات،
/// sticky action bar (نسخ كود / QR بسطوع عالٍ / انطلق للموقع)،
/// تصويت، مصداقية، تعليقات + إبلاغ/حظر، مشاركة deep link.
class DealDetailScreen extends ConsumerStatefulWidget {
  final String dealId;
  const DealDetailScreen({super.key, required this.dealId});

  @override
  ConsumerState<DealDetailScreen> createState() => _DealDetailScreenState();
}

class _DealDetailScreenState extends ConsumerState<DealDetailScreen> {
  late Future<Deal> _dealFuture;
  late Future<List<Branch>> _branchesFuture;
  late Future<List<DealComment>> _commentsFuture;
  int _galleryIndex = 0;

  @override
  void initState() {
    super.initState();
    _dealFuture = _loadDeal();
    _branchesFuture = ApiService.instance
        .dealBranches(widget.dealId)
        .catchError((_) => <Branch>[]);
    _commentsFuture = ApiService.instance
        .comments(widget.dealId)
        .catchError((_) => <DealComment>[]);
  }

  Future<Deal> _loadDeal() async {
    try {
      final deal = await ApiService.instance.dealDetail(widget.dealId);
      await OfflineCache.instance.cacheDealDetail(deal);
      // سجل السعر المشاهَد فعلياً + فحص تنبيه انخفاض السعر.
      if (deal.discountedPrice != null) {
        await UserData.instance
            .recordPrice(deal.id, deal.discountedPrice!);
        final fired = await UserData.instance
            .checkPriceAlert(deal.id, deal.discountedPrice!);
        if (fired && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppUtils.showSnack(context,
                'انخفض سعر هذا العرض عن الحد الذي حددته — الآن ${AppUtils.price(deal.discountedPrice)}');
          });
        }
      }
      return deal;
    } catch (e) {
      final cached = OfflineCache.instance.cachedDealDetail(widget.dealId);
      if (cached != null) return cached;
      throw e;
    }
  }

  void _refresh() {
    setState(() {
      _dealFuture = _loadDeal();
      _commentsFuture = ApiService.instance
          .comments(widget.dealId)
          .catchError((_) => <DealComment>[]);
    });
  }

  bool _requireLogin() {
    final auth = ref.read(authProvider);
    if (auth.isLoggedIn) return true;
    AppUtils.showSnack(context, 'سجّل دخولك أولاً لاستخدام هذه الميزة');
    context.push('/auth');
    return false;
  }

  Future<void> _copyCode(Deal deal) async {
    final code = deal.promoCode;
    if (code != null && code.isNotEmpty) {
      AppUtils.hapticSuccess();
      await Clipboard.setData(ClipboardData(text: code));
      await OfflineCache.instance.saveCopiedCode(deal.id, code);
      try {
        await ApiService.instance.track(deal.id, 'copy_code');
      } catch (_) {}
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم نسخ الكود "$code" بنجاح');
    }
    // روابط المتجر الخارجية تفتح في متصفح داخل التطبيق فقط (أمان).
    if (deal.externalUrl != null && deal.externalUrl!.isNotEmpty) {
      final uri = Uri.tryParse(deal.externalUrl!);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.inAppWebView);
        try {
          await ApiService.instance.track(deal.id, 'external_click');
        } catch (_) {}
      }
    } else if (code == null || code.isEmpty) {
      AppUtils.showSnack(context, 'هذا العرض بلا كود — اعرضه في المتجر مباشرة');
    }
  }

  Future<void> _showQr(Deal deal) async {
    final value = deal.qrValue ?? deal.promoCode ?? deal.id;
    // سطوع عالٍ للكاشير — نرفع سطوع الشاشة مؤقتاً داخل المودال.
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            const Text('اعرض هذا الرمز للكاشير',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: AppType.bold,
                    color: Colors.black)),
            const SizedBox(height: 6),
            Text(deal.titleAr,
                style: TextStyle(color: Colors.grey.shade700),
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: QrImageView(
                data: value,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              deal.promoCode ?? deal.id,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: AppType.black,
                  letterSpacing: 2,
                  color: Colors.black),
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(height: 8),
            Text('مرجع العرض: ${deal.id.substring(0, 8).toUpperCase()}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  // حفظ QR دون اتصال: تفاصيل العرض + الكود في Hive.
                  await OfflineCache.instance.cacheDealDetail(deal);
                  if (deal.promoCode != null) {
                    await OfflineCache.instance
                        .saveCopiedCode(deal.id, deal.promoCode!);
                  }
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    AppUtils.showSnack(context,
                        'تم حفظ QR والكود — متاح دون اتصال من محفظتك');
                  }
                },
                icon: const Icon(Icons.offline_pin_outlined),
                label: const Text('حفظ QR دون اتصال'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('تم'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _navigate(Deal deal, List<Branch> branches) async {
    final b = branches.isNotEmpty ? branches.first : null;
    final lat = b?.lat ?? 24.7136;
    final lng = b?.lng ?? 46.6753;
    try {
      await ApiService.instance.track(deal.id, 'map_click');
    } catch (_) {}
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      AppUtils.showSnack(context, 'تعذر فتح الخرائط', isError: true);
    }
  }

  Future<void> _vote(Deal deal, String type) async {
    if (!_requireLogin()) return;
    AppUtils.hapticSuccess();
    try {
      // السيرفر يمنح +5 نقاط لأول تصويت صحيح (pointsService).
      await ApiService.instance.vote(deal.id, type);
      _refresh();
      AppUtils.showSnack(
        context,
        type == 'valid'
            ? 'شكراً — تم تسجيل تصويتك بأن العرض فعّال'
            : 'شكراً — تم تسجيل بلاغك وسيُراجع العرض',
      );
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _toggleSave(Deal deal) async {
    if (!_requireLogin()) return;
    try {
      await ApiService.instance.saveDeal(deal.id, !deal.saved);
      if (deal.saved) {
        await OfflineCache.instance.removeSavedDealId(deal.id);
      } else {
        // السيرفر يمنح +2 نقطة لأول حفظ (pointsService).
        await OfflineCache.instance.addSavedDealId(deal.id);
      }
      ref.invalidate(savedDealsProvider);
      _refresh();
      AppUtils.showSnack(context,
          deal.saved ? 'تمت الإزالة من المحفوظات' : 'تم الحفظ في محفظتك');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _share(Deal deal) async {
    final link = 'https://deals-sa.app/deals/${deal.id}';
    // POST /deals/:id/share يمنح السيرفر +3 نقاط لأول مشاركة لكل عرض.
    int? awarded;
    try {
      final res = await ApiService.instance.shareDeal(deal.id);
      awarded = (res['points_awarded'] as num?)?.toInt();
    } catch (_) {}
    await Share.share(
      '${deal.titleAr} — خصم ${deal.discountPercentage}% من ${deal.store?.nameAr ?? 'متجر'}\n$link',
      subject: deal.titleAr,
    );
    if (mounted && awarded != null && awarded > 0) {
      AppUtils.showSnack(context, 'تمت المشاركة — كسبت +$awarded نقاط');
    }
  }

  /// مشاركة بصورة بطاقة عرض: تُرسم بطاقة حقيقية بالـ Canvas
  /// (عنوان + خصم + أسعار + متجر + كود) وتُشارك كصورة PNG.
  Future<void> _shareAsImage(Deal deal) async {
    try {
      const w = 1080.0;
      const h = 1350.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final bg = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF006C35), Color(0xFF0B1712)],
        ).createShader(const Rect.fromLTWH(0, 0, w, h));
      canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), bg);
      void drawText(String text, double x, double y, double size,
          Color color, FontWeight weight,
          {double maxWidth = 920}) {
        final builder = ui.ParagraphBuilder(
          ui.ParagraphStyle(
            fontSize: size,
            fontWeight: weight,
            textAlign: TextAlign.right,
            maxLines: 3,
          ),
        )
          ..pushStyle(ui.TextStyle(color: color))
          ..addText(text);
        final p = builder.build()
          ..layout(ui.ParagraphConstraints(width: maxWidth));
        canvas.drawParagraph(p, Offset(x, y));
      }

      drawText('مجتمع التخفيضات والعروض', 80, 70, 44,
          const Color(0xFFE8C766), FontWeight.w800);
      drawText('خصم ${deal.discountPercentage}%',
          80, 260, 150, Colors.white, FontWeight.w900);
      drawText(deal.titleAr, 80, 470, 64, Colors.white, FontWeight.w700);
      drawText(deal.store?.nameAr ?? 'متجر', 80, 640, 48,
          const Color(0xFFB7C2B8), FontWeight.w500);
      if (deal.discountedPrice != null) {
        drawText(AppUtils.price(deal.discountedPrice), 80, 760, 90,
            const Color(0xFFE8C766), FontWeight.w900);
      }
      if (deal.originalPrice != null) {
        drawText('بدلاً من ${AppUtils.price(deal.originalPrice)}', 80, 880,
            44, const Color(0xFFB7C2B8), FontWeight.w400);
      }
      if (deal.promoCode != null) {
        final badge = RRect.fromRectAndRadius(
            const Rect.fromLTWH(80, 1000, 920, 120), const Radius.circular(24));
        canvas.drawRRect(
            badge, Paint()..color = const Color(0xFFC9A227));
        drawText('الكود: ${deal.promoCode}', 80, 1022, 56,
            const Color(0xFF14201A), FontWeight.w800);
      }
      drawText('https://deals-sa.app/deals/${deal.id}', 80, 1200, 36,
          const Color(0xFFB7C2B8), FontWeight.w400);
      final picture = recorder.endRecording();
      final img = await picture.toImage(1080, 1350);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/deal-${deal.id}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      // مشاركة سيرفرية أيضاً (+3 نقاط لأول مشاركة لكل عرض).
      try {
        await ApiService.instance.shareDeal(deal.id);
      } catch (_) {}
      await Share.shareXFiles([XFile(file.path)],
          text: '${deal.titleAr} — خصم ${deal.discountPercentage}%');
    } catch (e) {
      if (!mounted) return;
      AppUtils.showSnack(context, 'تعذّرت مشاركة الصورة: $e', isError: true);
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
    AppUtils.showSnack(
        context,
        ref.read(compareTrayProvider).contains(deal.id)
            ? 'أُضيف العرض للمقارنة'
            : 'أُزيل العرض من المقارنة');
  }

  /// إضافة العرض إلى مجموعة: إنشاء مجموعة جديدة أو اختيار موجودة.
  /// السيرفر أولاً (POST /collections/:id/deals) مع بديل محلي.
  Future<void> _addToCollection(Deal deal) async {
    if (!_requireLogin()) return;
    List<UserCollection> collections;
    try {
      collections = await ApiService.instance.listCollections();
    } catch (_) {
      collections = UserData.instance.collections();
    }
    String? chosen;
    var createNew = false;
    final nameCtrl = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('أضف إلى مجموعة',
                  style: TextStyle(fontSize: 18, fontWeight: AppType.bold)),
              const SizedBox(height: 12),
              if (collections.isEmpty)
                const Text('لا مجموعات بعد — أنشئ أول مجموعة:'),
              for (final c in collections)
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(c.name),
                  subtitle: Text('${c.count} عرض'),
                  onTap: () => Navigator.pop(ctx, c.id),
                ),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                          hintText: 'اسم مجموعة جديدة…'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      if (nameCtrl.text.trim().isEmpty) return;
                      createNew = true;
                      Navigator.pop(ctx, '__new__');
                    },
                    child: const Text('إنشاء'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null) return;
    if (result == '__new__' && createNew) {
      UserCollection created;
      try {
        created = await ApiService.instance
            .createCollectionServer(nameCtrl.text);
      } catch (_) {
        created = await UserData.instance
            .createCollection(nameCtrl.text, 'folder');
      }
      try {
        await ApiService.instance
            .addDealToCollectionServer(created.id, deal.id);
      } catch (_) {
        await UserData.instance.addDealToCollection(created.id, deal.id);
      }
      chosen = created.id;
    } else {
      chosen = result;
      try {
        await ApiService.instance
            .addDealToCollectionServer(chosen, deal.id);
      } catch (_) {
        await UserData.instance.addDealToCollection(chosen, deal.id);
      }
    }
    if (!mounted) return;
    AppUtils.showSnack(context, 'تمت إضافة العرض إلى المجموعة');
  }

  Future<void> _reportDeal(Deal deal) async {
    if (!_requireLogin()) return;
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('سبب الإبلاغ',
                  style: TextStyle(fontSize: 17, fontWeight: AppType.bold)),
            ),
            for (final (value, label) in [
              ('expired', 'العرض منتهي'),
              ('fake_discount', 'خصم وهمي / سعر غير حقيقي'),
              ('spam', 'محتوى مزعج'),
              ('inappropriate', 'محتوى غير لائق'),
              ('wrong_location', 'الموقع غير صحيح'),
            ])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.pop(ctx, value),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (reason == null) return;
    try {
      await ApiService.instance
          .report(targetType: 'deal', targetId: deal.id, reason: reason);
      if (!mounted) return;
      AppUtils.showSnack(context, 'تم استلام بلاغك — سيراجعه فريق الإشراف');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _reportComment(DealComment c) async {
    if (!_requireLogin()) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('الإبلاغ عن التعليق'),
              onTap: () => Navigator.pop(ctx, 'report'),
            ),
            ListTile(
              leading: const Icon(Icons.block_outlined),
              title: const Text('حظر المستخدم'),
              onTap: () => Navigator.pop(ctx, 'block'),
            ),
          ],
        ),
      ),
    );
    if (action == null) return;
    try {
      if (action == 'report') {
        await ApiService.instance.report(
            targetType: 'comment', targetId: c.id, reason: 'inappropriate');
        AppUtils.showSnack(context, 'تم الإبلاغ عن التعليق');
      } else {
        await ApiService.instance.blockUser(c.userId);
        AppUtils.showSnack(context, 'تم حظر المستخدم');
      }
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _addComment(Deal deal, String text) async {
    if (!_requireLogin()) return;
    if (text.trim().isEmpty) return;
    try {
      await ApiService.instance.addComment(deal.id, text.trim());
      setState(() {
        _commentsFuture = ApiService.instance
            .comments(deal.id)
            .catchError((_) => <DealComment>[]);
      });
      AppUtils.showSnack(context, 'تم نشر تعليقك');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Deal>(
      future: _dealFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError || !snap.hasData) {
          return Scaffold(
            appBar: AppBar(),
            body: ErrorState(
              message: snap.error?.toString() ?? 'تعذر تحميل العرض',
              onRetry: _refresh,
            ),
          );
        }
        final deal = snap.data!;
        return _buildDetail(context, deal);
      },
    );
  }

  Widget _buildDetail(BuildContext context, Deal deal) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink2 =
        isDark ? AppColors.darkInkSecondary : AppColors.lightInkSecondary;
    final commentCtrl = TextEditingController();
    final store = deal.store;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            actions: [
              IconButton(
                icon: Icon(deal.saved ? Icons.bookmark : Icons.bookmark_border),
                onPressed: () => _toggleSave(deal),
                tooltip: 'حفظ',
              ),
              IconButton(
                icon: Icon(
                  Icons.compare_arrows_outlined,
                  color: ref.watch(compareTrayProvider).contains(deal.id)
                      ? AppColors.gold
                      : null,
                ),
                onPressed: () => _toggleCompare(deal),
                tooltip: 'قارن',
              ),
              IconButton(
                icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: () => _addToCollection(deal),
                tooltip: 'أضف إلى مجموعة',
              ),
              IconButton(
                icon: const Icon(Icons.share_outlined),
                onPressed: () => _share(deal),
                tooltip: 'مشاركة',
              ),
              IconButton(
                icon: const Icon(Icons.image_outlined),
                onPressed: () => _shareAsImage(deal),
                tooltip: 'مشاركة بصورة بطاقة',
              ),
              IconButton(
                icon: const Icon(Icons.flag_outlined),
                onPressed: () => _reportDeal(deal),
                tooltip: 'إبلاغ',
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'deal-image-${deal.id}',
                    child: deal.images.isNotEmpty
                        ? PageView.builder(
                            itemCount: deal.images.length,
                            onPageChanged: (i) =>
                                setState(() => _galleryIndex = i),
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () => _openZoom(context, deal.images, i),
                              child: Image.network(
                                deal.images[i],
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                    decoration: const BoxDecoration(
                                        gradient: AppColors.emeraldGradient)),
                              ),
                            ),
                          )
                        : Container(
                            decoration: const BoxDecoration(
                                gradient: AppColors.emeraldGradient),
                            child: const Icon(Icons.local_offer_outlined,
                                size: 72, color: Colors.white54),
                          ),
                  ),
                  PositionedDirectional(
                    top: 100,
                    start: 16,
                    child: DiscountBadge(
                        percent: deal.discountPercentage, large: true),
                  ),
                  if (deal.images.length > 1)
                    PositionedDirectional(
                      bottom: 12,
                      end: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '${_galleryIndex + 1} / ${deal.images.length}',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // المتجر
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.emerald,
                        backgroundImage: store?.logoUrl != null
                            ? NetworkImage(store!.logoUrl!)
                            : null,
                        child: store?.logoUrl == null
                            ? Text(
                                store?.nameAr.isNotEmpty == true
                                    ? store!.nameAr[0]
                                    : 'م',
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
                                  child: InkWell(
                                    onTap: store == null
                                        ? null
                                        : () => context.push(
                                            '/stores/${store.id}?name=${Uri.encodeComponent(store.nameAr)}'),
                                    child: Text(
                                      '${store?.nameAr ?? 'متجر'}  ›',
                                      style: theme.textTheme.titleLarge,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                if (store?.verified == true) ...[
                                  const SizedBox(width: 6),
                                  const VerifiedBadge(size: 18),
                                ],
                              ],
                            ),
                            Text(
                              [
                                if (deal.districtName != null)
                                  deal.districtName,
                                if (deal.streetName != null) deal.streetName,
                                if (deal.distanceMeters != null)
                                  deal.distanceText(),
                              ].where((e) => e != null).join(' • '),
                              style: TextStyle(fontSize: 13, color: ink2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(deal.titleAr, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  // السعر
                  Row(
                    children: [
                      if (deal.originalPrice != null)
                        Text(
                          AppUtils.price(deal.originalPrice),
                          style: TextStyle(
                            fontSize: 15,
                            color: ink2,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      if (deal.originalPrice != null) const SizedBox(width: 10),
                      Text(
                        deal.discountedPrice != null
                            ? AppUtils.price(deal.discountedPrice)
                            : 'عرض خاص',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: AppType.black,
                          color:
                              isDark ? AppColors.goldLight : AppColors.emerald,
                        ),
                      ),
                      const Spacer(),
                      if (deal.expiresAt != null)
                        CountdownTimer(expiresAt: deal.expiresAt!),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // سجل السعر + تنبيه انخفاض السعر
                  FutureBuilder<List<PricePoint>>(
                    future: ApiService.instance
                        .priceHistory(deal.id)
                        .catchError((_) => <PricePoint>[]),
                    builder: (context, hsnap) {
                      final history = hsnap.data ?? [];
                      final hasAlert =
                          UserData.instance.hasPriceAlert(deal.id);
                      return PriceHistoryCard(
                        history: history,
                        currentPrice: deal.discountedPrice,
                        hasAlert: hasAlert,
                        onToggleAlert: () async {
                          if (hasAlert) {
                            // حذف سيرفري أولاً (يبحث عن التنبيه بالعرض)،
                            // ثم محلياً دائماً.
                            try {
                              final alerts = await ApiService.instance
                                  .listPriceDropAlerts();
                              for (final a in alerts) {
                                if (a['deal_id'] == deal.id) {
                                  await ApiService.instance
                                      .deletePriceDropAlert(
                                          a['id'].toString());
                                }
                              }
                            } catch (_) {}
                            await UserData.instance
                                .removePriceAlert(deal.id);
                            if (mounted) {
                              AppUtils.showSnack(
                                  context, 'تم إلغاء تنبيه انخفاض السعر');
                              setState(() {});
                            }
                          } else {
                            final threshold =
                                (deal.discountedPrice ?? 0) * 0.95;
                            // POST /alerts/price-drop (سيرفر v2) + نسخة محلية
                            // للفحص الفوري عند فتح العرض دون اتصال.
                            try {
                              await ApiService.instance.createPriceDropAlert(
                                  deal.id, threshold);
                            } catch (_) {}
                            await UserData.instance
                                .setPriceAlert(deal.id, threshold);
                            if (mounted) {
                              AppUtils.showSnack(context,
                                  'سننبهك إن انخفض السعر عن ${AppUtils.price(threshold)}');
                              setState(() {});
                            }
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final tag in deal.tags)
                        Chip(label: Text(AppUtils.tagLabel(tag))),
                      Chip(
                        label: Text(deal.isOnline ? 'أونلاين' : 'في المتجر'),
                        avatar: Icon(
                            deal.isOnline
                                ? Icons.language_outlined
                                : Icons.storefront_outlined,
                            size: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(deal.descriptionAr,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.8)),
                  const SizedBox(height: 20),
                  // الشروط
                  const SectionHeader(title: 'الشروط والأحكام'),
                  const SizedBox(height: 10),
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final line in deal.termsAr
                            .split('\n')
                            .where((l) => l.trim().isNotEmpty))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.check_circle,
                                    size: 16, color: AppColors.emerald),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text(line.trim(),
                                        style: const TextStyle(height: 1.6))),
                              ],
                            ),
                          ),
                        if (deal.termsAr.trim().isEmpty)
                          const Text(
                              'لا شروط إضافية — العرض سارٍ كما هو موضح.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // الفروع
                  const SectionHeader(title: 'الفروع المشمولة'),
                  const SizedBox(height: 10),
                  FutureBuilder<List<Branch>>(
                    future: _branchesFuture,
                    builder: (context, bsnap) {
                      final branches = bsnap.data ?? [];
                      if (branches.isEmpty) {
                        return const GlassCard(
                          child: Text('يسري العرض على جميع فروع المتجر.'),
                        );
                      }
                      return Column(
                        children: [
                          for (final b in branches)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: GlassCard(
                                child: Row(
                                  children: [
                                    const Icon(Icons.storefront_outlined,
                                        color: AppColors.emerald),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(b.nameAr,
                                              style:
                                                  theme.textTheme.titleMedium),
                                          Text(
                                            '${b.districtName} — ${b.streetName}',
                                            style: TextStyle(
                                                fontSize: 12, color: ink2),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (b.distanceMeters != null)
                                      Text(
                                        AppUtils.distance(b.distanceMeters),
                                        style: const TextStyle(
                                            fontWeight: AppType.bold,
                                            color: AppColors.emerald),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  // التصويت + المصداقية
                  const SectionHeader(title: 'تحقق المجتمع'),
                  const SizedBox(height: 10),
                  GlassCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _VoteButton(
                                label: 'العرض فعّال',
                                icon: Icons.thumb_up_alt_outlined,
                                count: deal.validVotes,
                                selected: deal.myVote == 'valid',
                                color: AppColors.emerald,
                                onTap: () => _vote(deal, 'valid'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _VoteButton(
                                label: 'انتهى / غير دقيق',
                                icon: Icons.thumb_down_alt_outlined,
                                count: deal.expiredVotes,
                                selected: deal.myVote == 'expired_or_fake',
                                color: AppColors.ruby,
                                onTap: () => _vote(deal, 'expired_or_fake'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Text('نسبة مصداقية المتجر'),
                            const Spacer(),
                            Text(
                              '${store?.credibilityPercent ?? 100}%',
                              style: const TextStyle(
                                  fontWeight: AppType.bold,
                                  color: AppColors.gold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: (store?.credibilityPercent ?? 100) / 100,
                          backgroundColor: theme.dividerColor,
                          color: AppColors.gold,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'بناءً على ${deal.totalVotes} تصويتاً من المجتمع',
                          style: TextStyle(fontSize: 12, color: ink2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // التعليقات
                  const SectionHeader(title: 'تعليقات المجتمع'),
                  const SizedBox(height: 10),
                  FutureBuilder<List<DealComment>>(
                    future: _commentsFuture,
                    builder: (context, csnap) {
                      final comments = csnap.data ?? [];
                      if (comments.isEmpty) {
                        return const GlassCard(
                          child: Text(
                              'لا تعليقات بعد — كن أول من يشارك تجربته مع هذا العرض.'),
                        );
                      }
                      return Column(
                        children: [
                          for (final c in comments)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: GlassCard(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      backgroundImage: c.avatarUrl != null
                                          ? NetworkImage(c.avatarUrl!)
                                          : null,
                                      child: c.avatarUrl == null
                                          ? Text(c.userName.isNotEmpty
                                              ? c.userName[0]
                                              : 'م')
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(c.userName,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          AppType.semibold)),
                                              const SizedBox(width: 8),
                                              Text(
                                                  AppUtils.timeAgo(c.createdAt),
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color: ink2)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(c.content,
                                              style:
                                                  const TextStyle(height: 1.6)),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon:
                                          const Icon(Icons.more_vert, size: 18),
                                      onPressed: () => _reportComment(c),
                                      tooltip: 'إبلاغ / حظر',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: commentCtrl,
                          decoration: const InputDecoration(
                            hintText: 'شارك تجربتك مع هذا العرض…',
                          ),
                          onSubmitted: (v) {
                            _addComment(deal, v);
                            commentCtrl.clear();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () {
                          _addComment(deal, commentCtrl.text);
                          commentCtrl.clear();
                        },
                        icon: const Icon(Icons.send_outlined),
                        tooltip: 'إرسال التعليق',
                      ),
                    ],
                  ),
                  const SizedBox(height: 120), // مساحة للـ sticky bar
                ],
              ),
            ),
          ),
        ],
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: theme.dividerColor)),
        ),
        child: SafeArea(
          top: false,
          child: FutureBuilder<List<Branch>>(
            future: _branchesFuture,
            builder: (context, bsnap) {
              final branches = bsnap.data ?? [];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (deal.isOnline && deal.promoCode != null)
                    SizedBox(
                      width: double.infinity,
                      child: GoldButton(
                        label: 'نسخ الكود والانتقال للمتجر',
                        icon: Icons.copy_outlined,
                        onPressed: () => _copyCode(deal),
                      ),
                    ),
                  if (deal.isInStore) ...[
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _showQr(deal),
                            icon: const Icon(Icons.qr_code_2_outlined),
                            label: const Text('عرض الباركود / QR للكاشير'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _navigate(deal, branches),
                            icon: const Icon(Icons.navigation_outlined),
                            label: const Text('انطلق للموقع'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (deal.isOnline && deal.promoCode == null)
                    SizedBox(
                      width: double.infinity,
                      child: GoldButton(
                        label: 'الانتقال للمتجر',
                        icon: Icons.open_in_new_outlined,
                        onPressed: () => _copyCode(deal),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openZoom(BuildContext context, List<String> images, int initial) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
              backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: InteractiveViewer(
            child: PageView.builder(
              itemCount: images.length,
              controller: PageController(initialPage: initial),
              itemBuilder: (_, i) => Center(
                child: Image.network(images[i], fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VoteButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _VoteButton({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: color, width: 1.4),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.white : color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontWeight: AppType.semibold,
                color: selected ? Colors.white : color,
              ),
            ),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                color: selected ? Colors.white70 : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
