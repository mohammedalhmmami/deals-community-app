import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/recommendations.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// «نقاطي ومكافآتي»: رصيد النقاط الحقيقي — يُمنح من أفعال فعلية
/// (تصويت فعّال +10، حفظ عرض +5، نسخ كود +5، مشاركة +5)،
/// مع مستوى وتقدّم نحو المستوى التالي وسجل كامل.
class PointsScreen extends ConsumerStatefulWidget {
  const PointsScreen({super.key});

  @override
  ConsumerState<PointsScreen> createState() => _PointsScreenState();
}

class _PointsScreenState extends ConsumerState<PointsScreen> {
  int? _serverBalance;
  List<PointEntry>? _serverLedger;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// النقاط سيرفرية أولاً (GET /users/me/points يردّ الرصيد والسجل)؛
  /// السيرفر يمنحها تلقائياً: تصويت +5، حفظ +2، مشاركة +3، مراجعة +10،
  /// تنبيه سعر متحقق +2. بلا اتصال يُعرض السجل المحلي.
  Future<void> _load() async {
    try {
      final data = await ApiService.instance.pointsData();
      if (mounted) {
        setState(() {
          _serverBalance = data.balance;
          _serverLedger = data.history;
        });
      }
    } catch (_) {
      // بلا اتصال: يُعرض السجل المحلي كما هو.
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balance = _serverBalance ?? UserData.instance.pointsBalance();
    final ledger = _serverLedger ?? UserData.instance.pointsLedger();
    final level = PointsLevel.levelFor(balance);
    return Scaffold(
      appBar: AppBar(title: const Text('نقاطي ومكافآتي')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GlassCard(
                  tint: AppColors.emeraldDeep,
                  child: Column(
                    children: [
                      const Icon(Icons.stars_outlined,
                          size: 40, color: AppColors.goldLight),
                      const SizedBox(height: 8),
                      Text(
                        '$balance نقطة',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: AppType.black,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          'مستوى ${level.name}',
                          style: const TextStyle(
                              fontWeight: AppType.bold, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: level.progress(balance),
                        backgroundColor: Colors.white24,
                        color: AppColors.goldLight,
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        level.nextMin == null
                            ? 'وصلت لأعلى مستوى — ${level.perk}'
                            : 'تبقّى ${level.nextMin! - balance} نقطة لمستوى ${PointsLevel.levels[PointsLevel.levels.indexOf(level) + 1].name} — ${level.perk}',
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      if (_serverBalance == null)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'بلا اتصال — يُعرض رصيدك المحلي وسيُزامَن مع السيرفر عند الاتصال',
                            style: TextStyle(
                                color: Colors.white54, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('كيف تكسب النقاط؟', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                const _EarnRow(
                    icon: Icons.thumb_up_alt_outlined,
                    label: 'تصويت بأن العرض فعّال',
                    points: '+5'),
                const _EarnRow(
                    icon: Icons.bookmark_outlined,
                    label: 'حفظ عرض في محفظتك',
                    points: '+2'),
                const _EarnRow(
                    icon: Icons.share_outlined,
                    label: 'مشاركة عرض مع صديق',
                    points: '+3'),
                const _EarnRow(
                    icon: Icons.rate_review_outlined,
                    label: 'تقييم متجر',
                    points: '+10'),
                const _EarnRow(
                    icon: Icons.trending_down_outlined,
                    label: 'تنبيه انخفاض سعر يتحقق فعلاً',
                    points: '+2'),
                const SizedBox(height: 20),
                Text('سجل النقاط', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                if (ledger.isEmpty)
                  const EmptyState(
                    icon: Icons.history_outlined,
                    title: 'لا نقاط بعد',
                    subtitle:
                        'صوّت على عرض أو احفظه أو انسخ كوداً لتبدأ بجمع النقاط',
                  )
                else
                  for (final e in ledger)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassCard(
                        child: Row(
                          children: [
                            const Icon(Icons.stars_outlined,
                                color: AppColors.gold),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.label,
                                      style: const TextStyle(
                                          fontWeight: AppType.semibold)),
                                  Text(AppUtils.timeAgo(e.createdAt),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: theme.textTheme.bodySmall?.color)),
                                ],
                              ),
                            ),
                            Text(
                              '+${e.points}',
                              style: const TextStyle(
                                  fontWeight: AppType.bold,
                                  color: AppColors.emerald,
                                  fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}

class _EarnRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String points;
  const _EarnRow(
      {required this.icon, required this.label, required this.points});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: AppColors.emerald, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(points,
              style: const TextStyle(
                  fontWeight: AppType.bold, color: AppColors.gold)),
        ],
      ),
    );
  }
}
