import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// صفحة المتجر: معلوماته، مصداقيته، متوسط تقييمه، عروضه،
/// ومراجعات المجتمع (نجوم 1–5 + نص + صور من المعرض) — تُحفظ محلياً
/// وتحدّث متوسط التقييم المعروض فوراً.
class StoreScreen extends ConsumerStatefulWidget {
  final String storeId;
  final String storeName;
  const StoreScreen({super.key, required this.storeId, this.storeName = ''});

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  late Future<List<Deal>> _dealsFuture;
  List<StoreReview> _reviews = [];
  double? _serverAverage;
  Deal? _firstDeal;

  @override
  void initState() {
    super.initState();
    _dealsFuture = _loadDeals();
    _reviews = UserData.instance.reviewsOf(widget.storeId);
    _loadServerReviews();
  }

  Future<List<Deal>> _loadDeals() async {
    final all = await ApiService.instance.deals(limit: 50);
    final mine =
        all.where((d) => d.storeId == widget.storeId).toList();
    if (mine.isNotEmpty) _firstDeal = mine.first;
    return mine;
  }

  /// المراجعات سيرفرية أولاً (GET /stores/:id/reviews — المتوسط
  /// والعدد والقائمة)؛ دون اتصال تُعرض المراجعات المحلية.
  Future<void> _loadServerReviews() async {
    try {
      final data = await ApiService.instance.storeReviews(widget.storeId);
      if (!mounted) return;
      setState(() {
        _reviews = data.reviews;
        _serverAverage = data.average;
      });
    } catch (_) {}
  }

  void _refreshReviews() => _loadServerReviews();

  double get _avgRating =>
      _serverAverage ??
      UserData.instance.averageRating(widget.storeId);

  /// متوسط التقييم المعروض: مراجعات المستخدمين إن وُجدت، وإلا
  /// مصداقية المتجر من السيرفر (من 5).
  double get _displayRating =>
      _reviews.isEmpty ? (_firstDeal?.store?.credibilityScore ?? 5.0) : _avgRating;

  Future<void> _addReview() async {
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn) {
      AppUtils.showSnack(context, 'سجّل دخولك أولاً لكتابة مراجعة');
      context.push('/auth');
      return;
    }
    final textCtrl = TextEditingController();
    var rating = 5;
    final photos = <String>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('قيّم المتجر'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        icon: Icon(
                          i <= rating ? Icons.star : Icons.star_border,
                          color: AppColors.gold,
                          size: 32,
                        ),
                        onPressed: () => setSheet(() => rating = i),
                      ),
                  ],
                ),
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'شارك تجربتك مع هذا المتجر…',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final p in photos)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(File(p),
                            width: 64, height: 64, fit: BoxFit.cover),
                      ),
                    InkWell(
                      onTap: () async {
                        final picker = ImagePicker();
                        final picked = await picker.pickMultiImage();
                        if (picked.isEmpty) return;
                        setSheet(() =>
                            photos.addAll(picked.map((e) => e.path)));
                      },
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.gold),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.add_a_photo_outlined,
                            color: AppColors.gold),
                      ),
                    ),
                  ],
                ),
                const Text('أضف صوراً من تجربتك (اختياري)',
                    style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نشر المراجعة')),
          ],
        ),
      ),
    );
    if (ok == true) {
      // POST /stores/:id/reviews (سيرفر v2) — يمنح +10 نقاط ويحدّث
      // متوسط التقييم؛ الصور المحلية تُحفظ في نسخة الجهاز فقط لأن
      // السيرفر يتوقع روابط URL لا مسارات ملفات.
      try {
        await ApiService.instance
            .addStoreReview(widget.storeId, rating, textCtrl.text);
      } catch (_) {}
      await UserData.instance.addReview(
        storeId: widget.storeId,
        storeName: widget.storeName.isNotEmpty
            ? widget.storeName
            : (_firstDeal?.store?.nameAr ?? 'متجر'),
        rating: rating,
        text: textCtrl.text,
        photoPaths: photos,
      );
      _refreshReviews();
      AppUtils.showSnack(context, 'شكراً — تم نشر مراجعتك');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = widget.storeName.isNotEmpty
        ? widget.storeName
        : (_firstDeal?.store?.nameAr ?? 'متجر');
    final store = _firstDeal?.store;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addReview,
        icon: const Icon(Icons.rate_review_outlined),
        label: const Text('قيّم المتجر'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AppColors.emerald,
                  backgroundImage: store?.logoUrl != null
                      ? NetworkImage(store!.logoUrl!)
                      : null,
                  child: store?.logoUrl == null
                      ? Text(name.isNotEmpty ? name[0] : 'م',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 24))
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(name,
                                style: theme.textTheme.titleLarge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                          if (store?.verified == true) ...[
                            const SizedBox(width: 6),
                            const VerifiedBadge(size: 18),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Row(
                            children: [
                              for (var i = 1; i <= 5; i++)
                                Icon(
                                  i <= _displayRating.round()
                                      ? Icons.star
                                      : Icons.star_border,
                                  size: 18,
                                  color: AppColors.gold,
                                ),
                            ],
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${_displayRating.toStringAsFixed(1)} / 5',
                            style:
                                const TextStyle(fontWeight: AppType.bold),
                          ),
                          Text(
                            ' (${_reviews.length} مراجعة)',
                            style: TextStyle(
                                fontSize: 12,
                                color: theme.textTheme.bodySmall?.color),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'نسبة مصداقية المتجر: ${store?.credibilityPercent ?? 100}%',
                        style: TextStyle(
                            fontSize: 12,
                            color: theme.textTheme.bodySmall?.color),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('عروض المتجر', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 10),
          FutureBuilder<List<Deal>>(
            future: _dealsFuture,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const DealListShimmer();
              }
              if (snap.hasError) {
                return ErrorState(
                  message: snap.error.toString(),
                  onRetry: () =>
                      setState(() => _dealsFuture = _loadDeals()),
                );
              }
              final deals = snap.data ?? [];
              if (deals.isEmpty) {
                return const GlassCard(
                  child: Text('لا عروض نشطة لهذا المتجر حالياً.'),
                );
              }
              return Column(
                children: [
                  for (final d in deals)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DealCard(
                        deal: d,
                        onTap: () => context.push('/deals/${d.id}'),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Text('مراجعات المجتمع', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 10),
          if (_reviews.isEmpty)
            const GlassCard(
              child: Text('لا مراجعات بعد — كن أول من يقيّم هذا المتجر.'),
            )
          else
            for (final r in _reviews)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Row(
                            children: [
                              for (var i = 1; i <= 5; i++)
                                Icon(
                                  i <= r.rating
                                      ? Icons.star
                                      : Icons.star_border,
                                  size: 16,
                                  color: AppColors.gold,
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(AppUtils.timeAgo(r.createdAt),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: theme.textTheme.bodySmall?.color)),
                        ],
                      ),
                      if (r.text.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(r.text, style: const TextStyle(height: 1.6)),
                      ],
                      if (r.photoPaths.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 72,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: r.photoPaths.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) => ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(File(r.photoPaths[i]),
                                  width: 72, height: 72, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox(width: 72, height: 72)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
