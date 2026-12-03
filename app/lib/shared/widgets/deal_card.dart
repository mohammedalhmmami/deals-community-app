import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/utils.dart';
import 'countdown_timer.dart';
import 'glass_card.dart';

/// بطاقة العرض الاحترافية:
/// صورة عالية + شارة خصم متدرجة + سعر قبل/بعد + مسافة وحي وشارع
/// + مصداقية المتجر + عدّاد تنازلي + تصويت وحفظ — بلا ازدحام ولا نص مقصوص.
class DealCard extends StatelessWidget {
  final Deal deal;
  final VoidCallback? onTap;
  final VoidCallback? onSave;
  final VoidCallback? onVoteValid;
  final VoidCallback? onCompare;
  final bool inCompare;
  final bool showDistance;
  const DealCard({
    super.key,
    required this.deal,
    this.onTap,
    this.onSave,
    this.onVoteValid,
    this.onCompare,
    this.inCompare = false,
    this.showDistance = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink2 =
        isDark ? AppColors.darkInkSecondary : AppColors.lightInkSecondary;
    final store = deal.store;
    final imageUrl = deal.images.isNotEmpty ? deal.images.first : null;

    return GlassCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── الصورة + شارات ──
          Stack(
            children: [
              Hero(
                tag: 'deal-image-${deal.id}',
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppRadius.lg)),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: imageUrl != null
                        ? Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _imageFallback(context),
                            loadingBuilder: (_, child, progress) =>
                                progress == null
                                    ? child
                                    : _imageFallback(context),
                          )
                        : _imageFallback(context),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 10,
                start: 10,
                child: DiscountBadge(percent: deal.discountPercentage),
              ),
              if (deal.isFeatured)
                PositionedDirectional(
                  top: 10,
                  end: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      gradient: AppColors.goldGradient,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, size: 13, color: Colors.white),
                        SizedBox(width: 4),
                        Text('مميز',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: AppType.bold)),
                      ],
                    ),
                  ),
                ),
              if (deal.expiresWithin24h)
                PositionedDirectional(
                  bottom: 10,
                  start: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer_outlined,
                            size: 13, color: Colors.white),
                        const SizedBox(width: 4),
                        CountdownTimer(
                          expiresAt: deal.expiresAt!,
                          compact: true,
                          textStyle: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: AppType.semibold),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          // ── المحتوى ──
          Padding(
            padding: AppSpacing.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (store?.logoUrl != null)
                      CircleAvatar(
                        radius: 14,
                        backgroundImage: NetworkImage(store!.logoUrl!),
                        onBackgroundImageError: (_, __) {},
                      )
                    else
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.emerald,
                        child: Text(
                          (store?.nameAr.isNotEmpty == true
                              ? store!.nameAr[0]
                              : 'م'),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: AppType.bold),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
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
                    ),
                    if (store != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shield_outlined,
                              size: 14, color: AppColors.gold),
                          const SizedBox(width: 2),
                          Text('${store.credibilityPercent}%',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: AppType.semibold,
                                  color: ink2)),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  deal.titleAr,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 14, color: ink2),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        [
                          if (showDistance && deal.distanceMeters != null)
                            deal.distanceText(),
                          if (deal.districtName != null) deal.districtName,
                          if (deal.streetName != null) deal.streetName,
                        ].where((e) => e != null && e.isNotEmpty).join(' • '),
                        style: TextStyle(fontSize: 12, color: ink2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (deal.originalPrice != null)
                      Text(
                        AppUtils.price(deal.originalPrice),
                        style: TextStyle(
                          fontSize: 13,
                          color: ink2,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    if (deal.originalPrice != null) const SizedBox(width: 8),
                    Text(
                      deal.discountedPrice != null
                          ? AppUtils.price(deal.discountedPrice)
                          : 'عرض خاص',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: AppType.black,
                        color: isDark ? AppColors.goldLight : AppColors.emerald,
                      ),
                    ),
                    const Spacer(),
                    for (final tag in deal.tags.take(1))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          AppUtils.tagLabel(tag),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: AppType.semibold,
                            color: AppColors.goldDeep,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _VoteChip(
                      count: deal.validVotes,
                      voted: deal.myVote == 'valid',
                      onTap: onVoteValid,
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.remove_red_eye_outlined, size: 14, color: ink2),
                    const SizedBox(width: 3),
                    Text('${deal.viewsCount}',
                        style: TextStyle(fontSize: 12, color: ink2)),
                    const Spacer(),
                    if (onCompare != null)
                      IconButton(
                        onPressed: onCompare,
                        icon: Icon(
                          Icons.compare_arrows_outlined,
                          color:
                              inCompare ? AppColors.emerald : ink2,
                        ),
                        tooltip: inCompare
                            ? 'في المقارنة — اضغط للإزالة'
                            : 'قارن',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    if (onCompare != null) const SizedBox(width: 12),
                    IconButton(
                      onPressed: onSave,
                      icon: Icon(
                        deal.saved ? Icons.bookmark : Icons.bookmark_border,
                        color: deal.saved ? AppColors.gold : ink2,
                      ),
                      tooltip: deal.saved ? 'محفوظ' : 'حفظ',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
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

  Widget _imageFallback(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.emeraldGradient,
      ),
      child: const Center(
        child:
            Icon(Icons.local_offer_outlined, size: 56, color: Colors.white54),
      ),
    );
  }
}

class _VoteChip extends StatelessWidget {
  final int count;
  final bool voted;
  final VoidCallback? onTap;
  const _VoteChip({required this.count, required this.voted, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        AppUtils.hapticTap();
        onTap?.call();
      },
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: voted
              ? AppColors.emerald
              : (Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkSurface2
                  : AppColors.emeraldSoft),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.thumb_up_alt_outlined,
                size: 13, color: voted ? Colors.white : AppColors.emerald),
            const SizedBox(width: 4),
            Text(
              '$count فعّال',
              style: TextStyle(
                fontSize: 12,
                fontWeight: AppType.semibold,
                color: voted ? Colors.white : AppColors.emerald,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
