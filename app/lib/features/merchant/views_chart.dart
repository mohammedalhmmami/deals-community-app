import 'dart:math';
import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';

/// منحنى مشاهدات التاجر.
/// إن وفّر /merchants/dashboard/advanced مصفوفة daily_views (7 أيام)
/// يُرسم منحنى خطي بها؛ وإلا تُعرض أعمدة مشاهدات حقيقية حسب العرض
/// من لوحة التحكم الحالية — بلا تقديرات مفتعلة.
class MerchantViewsChart extends StatelessWidget {
  final Map<String, dynamic> advanced;
  final List<Deal> deals;
  const MerchantViewsChart(
      {super.key, required this.advanced, required this.deals});

  /// سيرفر v2: views_curve_7d = [{stat_date, views, code_copies, map_clicks}].
  List<double> get _daily {
    final raw = advanced['views_curve_7d'] ??
        advanced['daily_views'] ??
        advanced['dailyViews'];
    if (raw is List) {
      return raw
          .map((e) {
            if (e is num) return e.toDouble();
            if (e is Map) {
              final v = e['views'] ?? e['count'];
              return v is num ? v.toDouble() : 0.0;
            }
            return 0.0;
          })
          .toList();
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daily = _daily;
    final best = deals.isEmpty
        ? null
        : deals.reduce((a, b) => a.viewsCount >= b.viewsCount ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('مشاهدات آخر 7 أيام', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 10),
        GlassCard(
          child: daily.length >= 2
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 110,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _LineChartPainter(daily),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('قبل 7 أيام',
                            style: TextStyle(
                                fontSize: 11,
                                color: theme.textTheme.bodySmall?.color)),
                        Text(
                          'الإجمالي: ${daily.fold<double>(0, (a, b) => a + b).round()} مشاهدة',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: AppType.bold),
                        ),
                        Text('اليوم',
                            style: TextStyle(
                                fontSize: 11,
                                color: theme.textTheme.bodySmall?.color)),
                      ],
                    ),
                  ],
                )
              : deals.isEmpty
                  ? const Text('لا بيانات مشاهدات بعد — انشر عرضك الأول.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'المشاهدات حسب العرض (الباكند لا يوفّر تفصيلاً يومياً بعد)',
                          style: TextStyle(
                              fontSize: 12,
                              color: theme.textTheme.bodySmall?.color),
                        ),
                        const SizedBox(height: 12),
                        for (final d in (List<Deal>.of(deals)
                          ..sort((a, b) =>
                              b.viewsCount.compareTo(a.viewsCount))).take(5))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(d.titleAr,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13)),
                                    ),
                                    Text('${d.viewsCount}',
                                        style: const TextStyle(
                                            fontWeight: AppType.bold)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: best == null ||
                                          best.viewsCount == 0
                                      ? 0
                                      : d.viewsCount / best.viewsCount,
                                  backgroundColor: theme.dividerColor,
                                  color: AppColors.emeraldLight,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
        ),
        if (best != null) ...[
          const SizedBox(height: 12),
          GlassCard(
            tint: AppColors.goldSoft,
            child: Row(
              children: [
                const Icon(Icons.emoji_events_outlined,
                    color: AppColors.gold, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('أفضل عرض لديك',
                          style: TextStyle(
                              fontSize: 12, fontWeight: AppType.bold)),
                      Text(best.titleAr,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        '${best.viewsCount} مشاهدة • خصم ${best.discountPercentage}% • ${AppUtils.price(best.discountedPrice)}',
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
        ],
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<double> values;
  _LineChartPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = values.reduce(max);
    final range = maxV < 1 ? 1.0 : maxV;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final y = size.height - 8 - (values[i] / range) * (size.height - 16);
      points.add(Offset(x, y));
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    final area = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x55C9A227), Color(0x00C9A227)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.gold
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (final p in points) {
      canvas.drawCircle(p, 3.5, Paint()..color = AppColors.emeraldLight);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) => old.values != values;
}
