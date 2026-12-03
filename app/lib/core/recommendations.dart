import 'dart:math';
import 'models.dart';

/// منطق التوصيات والترند والمستويات — دوال نقية قابلة للاختبار،
/// تعمل على عروض حقيقية من GET /deals (لا بيانات وهمية).

/// نقاط توصية العرض: تصنيفات محفوظة/مهتم بها + متاجر متابَعة
/// (معرّفاتها من المحفوظات المحلية) + خصم + ثقة مجتمع + رواج + مسافة.
double scoreDeal(
  Deal deal, {
  Set<String> savedCategoryIds = const {},
  Set<String> followedStoreIds = const {},
}) {
  var score = 0.0;
  if (deal.isFeatured) score += 15;
  score += deal.discountPercentage * 0.5;
  score += deal.trustRatio * 20;
  score += log(deal.viewsCount + 1) * 2;
  if (savedCategoryIds.contains(deal.categoryId)) score += 25;
  if (followedStoreIds.contains(deal.storeId)) score += 20;
  if (deal.distanceMeters != null) {
    score -= min(deal.distanceMeters! / 1000, 20);
  }
  if (deal.expiresWithin24h) score += 8;
  return score;
}

/// «مخصّص لك»: أعلى العروض نقاطاً حسب اهتمامات المستخدم الفعلية.
List<Deal> recommendedDeals(
  List<Deal> all, {
  Set<String> savedCategoryIds = const {},
  Set<String> followedStoreIds = const {},
  int limit = 10,
}) {
  final sorted = List<Deal>.of(all)
    ..sort((a, b) => scoreDeal(b,
            savedCategoryIds: savedCategoryIds,
            followedStoreIds: followedStoreIds)
        .compareTo(scoreDeal(a,
            savedCategoryIds: savedCategoryIds,
            followedStoreIds: followedStoreIds)));
  return sorted.take(limit).toList();
}

/// «الأكثر رواجاً اليوم»: مشاهدات + أصوات فعّال + نسخ أكواد.
List<Deal> trendingDeals(List<Deal> all, {int limit = 10}) {
  final sorted = List<Deal>.of(all)
    ..sort((a, b) => (b.viewsCount + b.validVotes * 3 + b.codeCopiesCount * 2)
        .compareTo(a.viewsCount + a.validVotes * 3 + a.codeCopiesCount * 2));
  return sorted.take(limit).toList();
}

/// مستويات النقاط.
class PointsLevel {
  final String name;
  final int min;
  final int? nextMin;
  final String perk;
  const PointsLevel({
    required this.name,
    required this.min,
    this.nextMin,
    required this.perk,
  });

  static const List<PointsLevel> levels = [
    PointsLevel(
        name: 'برونزي', min: 0, nextMin: 100, perk: 'تصويت وحفظ العروض'),
    PointsLevel(
        name: 'فضي',
        min: 100,
        nextMin: 300,
        perk: 'شارة فضية بجانب اسمك في التعليقات'),
    PointsLevel(
        name: 'ذهبي',
        min: 300,
        nextMin: 600,
        perk: 'تنبيهات سعر فورية بلا حدود'),
    PointsLevel(
        name: 'بلاتيني',
        min: 600,
        nextMin: null,
        perk: 'أولوية في العروض الحصرية والمميزة'),
  ];

  static PointsLevel levelFor(int points) {
    PointsLevel current = levels.first;
    for (final l in levels) {
      if (points >= l.min) current = l;
    }
    return current;
  }

  /// التقدّم نحو المستوى التالي (0..1)؛ 1 إن كنت في أعلى مستوى.
  double progress(int points) {
    if (nextMin == null) return 1;
    final span = nextMin! - min;
    if (span <= 0) return 1;
    return ((points - min) / span).clamp(0.0, 1.0);
  }
}
