import 'dart:math';
import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';

/// سجل سعر العرض: رسم بياني بسيط للأسعار المشاهَدة فعلياً + فرق السعر
/// + زر تنبيه عند انخفاض السعر.
class PriceHistoryCard extends StatelessWidget {
  final List<PricePoint> history;
  final double? currentPrice;
  final bool hasAlert;
  final VoidCallback onToggleAlert;
  const PriceHistoryCard({
    super.key,
    required this.history,
    this.currentPrice,
    required this.hasAlert,
    required this.onToggleAlert,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drop = history.length >= 2
        ? history.first.price - history.last.price
        : null;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart_outlined, color: AppColors.gold),
              const SizedBox(width: 8),
              Text('سجل السعر', style: theme.textTheme.titleMedium),
              const Spacer(),
              if (drop != null && drop > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.emerald,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'انخفض ${AppUtils.price(drop)}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: AppType.bold),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (history.length < 2)
            Text(
              history.isEmpty
                  ? 'سنبدأ بتسجيل سعر هذا العرض من اليوم — عُد لاحقاً لترى تغيّراته.'
                  : 'سُجّل السعر الحالي ${AppUtils.price(history.last.price)} — ستظهر هنا أي تغيّرات قادمة في السعر.',
              style: TextStyle(
                  fontSize: 13, color: theme.textTheme.bodySmall?.color),
            )
          else
            SizedBox(
              height: 90,
              width: double.infinity,
              child: CustomPaint(
                painter: _PriceChartPainter(
                    history.map((e) => e.price).toList()),
              ),
            ),
          if (history.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'أول سعر مسجّل: ${AppUtils.price(history.first.price)}',
                  style: TextStyle(
                      fontSize: 12, color: theme.textTheme.bodySmall?.color),
                ),
                Text(
                  'آخر سعر: ${AppUtils.price(history.last.price)}',
                  style: TextStyle(
                      fontSize: 12, color: theme.textTheme.bodySmall?.color),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onToggleAlert,
              icon: Icon(
                hasAlert
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_outlined,
                size: 18,
              ),
              label: Text(hasAlert
                  ? 'تنبيه انخفاض السعر مفعّل — اضغط للإلغاء'
                  : 'نبّهني عند انخفاض السعر'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceChartPainter extends CustomPainter {
  final List<double> values;
  _PriceChartPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce(min);
    final maxV = values.reduce(max);
    final range = (maxV - minV).abs() < 0.01 ? 1.0 : (maxV - minV);
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : (i / (values.length - 1)) * size.width;
      final y = size.height -
          8 -
          ((values[i] - minV) / range) * (size.height - 16);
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
          colors: [Color(0x5500A651), Color(0x0000A651)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.emeraldLight
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (final p in points) {
      canvas.drawCircle(p, 3.5, Paint()..color = AppColors.gold);
    }
  }

  @override
  bool shouldRepaint(covariant _PriceChartPainter old) =>
      old.values != values;
}
