import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:deals_community/core/api_client.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/auth_store.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/geofence_service.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/offline_cache.dart';
import 'package:deals_community/core/providers.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/category_chip.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// تبويب "حسابي": الملف، النقاط، الإحالة، محفظتي
/// (محفوظات/أكواد منسوخة/مستردة/متاجر متابَعة)، إعدادات الإشعارات
/// + ساعات هدوء + نصف قطر، دخول التاجر، قانوني/دعم/حذف حساب.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _geoAlerts = false;
  double _radius = 1000;
  double _maxDaily = 3;
  bool _quietHours = true;
  bool _settingsLoading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final s = await ApiService.instance.notificationSettings();
      if (!mounted) return;
      setState(() {
        _geoAlerts = s['geo_alerts_enabled'] == true;
        _radius = ((s['geo_radius_meters'] ?? 1000) as num).toDouble();
        _maxDaily = ((s['max_daily_geo_pushes'] ?? 3) as num).toDouble();
        _settingsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _settingsLoading = false);
    }
  }

  Future<void> _patchSettings(Map<String, dynamic> patch) async {
    try {
      await ApiService.instance.updateNotificationSettings(patch);
    } on ApiFailure catch (e) {
      if (mounted) AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _shareReferral(AppUser user) async {
    final link = 'https://deals-sa.app/invite/${user.referralCode}';
    await Share.share(
      'انضم لمجتمع التخفيضات والعروض معي واحصل على نقاط إضافية!\n$link',
      subject: 'دعوة لمجتمع العروض',
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الحساب نهائياً'),
        content: const Text(
          'سيتم حذف بياناتك نهائياً (الملف، المحفوظات، التنبيهات، الأكواد) '
          'ولا يمكن التراجع عن هذا الإجراء. هل أنت متأكد؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.ruby),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authProvider.notifier).deleteAccount();
      if (!mounted) return;
      context.go('/onboarding');
      AppUtils.showSnack(context, 'تم حذف حسابك نهائياً. نتمنى لك التوفيق');
    } on ApiFailure catch (e) {
      AppUtils.showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _openLegal(String title, String body) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (_, ctrl) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: ctrl,
            children: [
              Text(title,
                  style:
                      const TextStyle(fontSize: 19, fontWeight: AppType.bold)),
              const SizedBox(height: 12),
              Text(body, style: const TextStyle(height: 1.9)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!auth.isLoggedIn || user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('حسابي')),
        body: EmptyState(
          icon: Icons.person_outline,
          title: 'أنت تتصفح كضيف',
          subtitle: 'سجّل دخولك لعرض نقاطك ومحفظتك وتنبيهاتك وإدارة متجرك',
          actionLabel: 'تسجيل الدخول',
          onAction: () => context.push('/auth'),
          secondaryLabel: 'متابعة التصفح',
          onSecondary: () => context.go('/'),
        ),
      );
    }

    final savedAsync = ref.watch(savedDealsProvider);
    final copied = OfflineCache.instance.copiedCodes();

    return Scaffold(
      appBar: AppBar(
        title: const Text('حسابي'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_outlined),
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              await ref.read(authProvider.notifier).signOut();
              if (mounted) context.go('/onboarding');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── الملف + النقاط ──
          GlassCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AppColors.emerald,
                  backgroundImage: user.avatarUrl != null
                      ? NetworkImage(user.avatarUrl!)
                      : null,
                  child: user.avatarUrl == null
                      ? Text(
                          user.fullName.isNotEmpty ? user.fullName[0] : 'م',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: AppType.bold),
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.fullName, style: theme.textTheme.titleLarge),
                      Text(user.phone ?? user.email ?? '',
                          style: TextStyle(
                              color: isDark
                                  ? AppColors.darkInkSecondary
                                  : AppColors.lightInkSecondary)),
                      if (user.isMerchant)
                        const Chip(
                          label: Text('تاجر موثّق'),
                          avatar: Icon(Icons.verified, size: 14),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: AppColors.goldGradient,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.stars_outlined, color: Colors.white),
                      Text('${user.pointsBalance}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: AppType.black,
                              fontSize: 16)),
                      const Text('نقطة',
                          style: TextStyle(color: Colors.white, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // ── الإحالة ──
          GlassCard(
            onTap: () => _shareReferral(user),
            child: Row(
              children: [
                const Icon(Icons.group_add_outlined,
                    color: AppColors.gold, size: 30),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ادعُ أصدقاءك واكسب نقاطاً',
                          style: TextStyle(fontWeight: AppType.bold)),
                      Text('شارك رابط إحالتك — كل صديق ينضم يمنحك نقاطاً',
                          style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                const Icon(Icons.share_outlined, size: 18),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ── محفظتي ──
          const SectionHeader(title: 'محفظتي'),
          const SizedBox(height: 8),
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: const [
              Tab(text: 'محفوظاتي'),
              Tab(text: 'أكواد منسوخة'),
              Tab(text: 'مستردة'),
              Tab(text: 'متاجر أتابعها'),
            ],
          ),
          SizedBox(
            height: 420,
            child: TabBarView(
              controller: _tabs,
              children: [
                savedAsync.when(
                  data: (list) => list.isEmpty
                      ? EmptyState(
                          icon: Icons.bookmark_border,
                          title: 'لا عروض محفوظة بعد',
                          subtitle: 'احفظ أي عرض ليظهر هنا وتصل إليه أوفلاين',
                          actionLabel: 'استكشف العروض الآن',
                          onAction: () => context.go('/'),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.only(top: 12),
                          itemCount: list.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, i) => DealCard(
                            deal: list[i],
                            onTap: () => context.push('/deals/${list[i].id}'),
                          ),
                        ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ErrorState(
                    message: e.toString(),
                    onRetry: () => ref.invalidate(savedDealsProvider),
                  ),
                ),
                copied.isEmpty
                    ? const EmptyState(
                        icon: Icons.copy_outlined,
                        title: 'لا أكواد منسوخة بعد',
                        subtitle: 'الأكواد التي تنسخها من العروض تظهر هنا',
                      )
                    : ListView(
                        padding: const EdgeInsets.only(top: 12),
                        children: [
                          for (final e in copied.entries)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.discount_outlined,
                                    color: AppColors.emerald),
                                title: Text(
                                  (e.value as Map)['code'] as String,
                                  textDirection: TextDirection.ltr,
                                ),
                                subtitle: Text(AppUtils.timeAgo(
                                    DateTime.tryParse(
                                            (e.value as Map)['at'] as String) ??
                                        DateTime.now())),
                                trailing: IconButton(
                                  icon: const Icon(Icons.copy_outlined),
                                  onPressed: () async {
                                    await Clipboard.setData(ClipboardData(
                                        text: (e.value as Map)['code']
                                            as String));
                                    if (mounted) {
                                      AppUtils.showSnack(
                                          context, 'تم نسخ الكود');
                                    }
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                EmptyState(
                  icon: Icons.redeem_outlined,
                  title: 'لا عمليات استرداد بعد',
                  subtitle: 'العروض التي تستردها في المتجر تظهر هنا',
                  actionLabel: 'استكشف العروض الآن',
                  onAction: () => context.go('/'),
                ),
                EmptyState(
                  icon: Icons.storefront_outlined,
                  title: 'لا متاجر متابَعة بعد',
                  subtitle: 'تابع متاجرك المفضلة ليصلك جديد عروضها',
                  actionLabel: 'ابحث عن متاجر',
                  onAction: () => context.go('/search'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // ── إعدادات الإشعارات ──
          const SectionHeader(title: 'إعدادات الإشعارات والموقع'),
          const SizedBox(height: 8),
          GlassCard(
            child: _settingsLoading
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      SwitchListTile(
                        title: const Text('التنبيهات الذكية عند المرور'),
                        subtitle: const Text(
                            'يتطلب إذن الموقع الدائم — يُطلب فقط عند التفعيل'),
                        value: _geoAlerts,
                        onChanged: (v) async {
                          if (v) {
                            final ok = await GeofenceService.instance
                                .startSmartAlerts();
                            if (!ok) {
                              if (!mounted) return;
                              AppUtils.showSnack(
                                context,
                                'فعّل إذن "الموقع دائماً" من الإعدادات',
                                isError: true,
                              );
                              return;
                            }
                          } else {
                            await GeofenceService.instance.stopSmartAlerts();
                          }
                          setState(() => _geoAlerts = v);
                          await _patchSettings({'geo_alerts_enabled': v});
                        },
                        contentPadding: EdgeInsets.zero,
                      ),
                      Row(
                        children: [
                          const Text('نصف قطر التنبيه'),
                          const Spacer(),
                          Text('${(_radius / 1000).toStringAsFixed(1)} كم'),
                        ],
                      ),
                      Slider(
                        value: _radius,
                        min: 500,
                        max: 5000,
                        divisions: 9,
                        onChanged: (v) => setState(() => _radius = v),
                        onChangeEnd: (v) =>
                            _patchSettings({'geo_radius_meters': v.round()}),
                      ),
                      Row(
                        children: [
                          const Text('أقصى عدد تنبيهات يومياً'),
                          const Spacer(),
                          Text('${_maxDaily.round()}'),
                        ],
                      ),
                      Slider(
                        value: _maxDaily,
                        min: 1,
                        max: 10,
                        divisions: 9,
                        onChanged: (v) => setState(() => _maxDaily = v),
                        onChangeEnd: (v) =>
                            _patchSettings({'max_daily_geo_pushes': v.round()}),
                      ),
                      SwitchListTile(
                        title: const Text('ساعات الهدوء (عدم الإزعاج ليلاً)'),
                        subtitle: const Text('23:00 — 08:00 افتراضياً'),
                        value: _quietHours,
                        onChanged: (v) {
                          setState(() => _quietHours = v);
                          _patchSettings({
                            'quiet_hours_start': v ? '23:00' : null,
                            'quiet_hours_end': v ? '08:00' : null,
                          });
                        },
                        contentPadding: EdgeInsets.zero,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          // ── مجموعاتي ونقاطي ──
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined,
                      color: AppColors.emerald),
                  title: const Text('مجموعاتي'),
                  subtitle: const Text('قوائم عروضك — رمضان، إلكترونيات…'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () => context.push('/collections'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading:
                      const Icon(Icons.stars_outlined, color: AppColors.gold),
                  title: const Text('نقاطي ومكافآتي'),
                  subtitle: const Text('رصيدك ومستواك وسجل النقاط'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () => context.push('/points'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.compare_arrows_outlined,
                      color: AppColors.tealAccent),
                  title: const Text('مقارنة العروض'),
                  subtitle: const Text('قارن حتى 3 عروض جنباً إلى جنب'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () => context.push('/compare'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ── دخول التاجر ──
          GoldButton(
            label: user.isMerchant
                ? 'لوحة تحكم متجري'
                : 'هل لديك متجر؟ سجّل متجرك وانشر عروضك',
            icon: Icons.storefront_outlined,
            onPressed: () => context.push(
                user.isMerchant ? '/merchant/dashboard' : '/merchant/register'),
          ),
          const SizedBox(height: 20),
          // ── قانوني ودعم وحذف ──
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('سياسة الخصوصية'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () => _openLegal(
                    'سياسة الخصوصية',
                    'نحترم خصوصيتك: نجمع موقعك فقط لتقديم العروض القريبة منك '
                        'وللتنبيهات الذكية التي تفعّلها بنفسك، ولا نبيع بياناتك '
                        'لأي طرف ثالث. يمكنك حذف حسابك وبياناتك نهائياً من هذه '
                        'الصفحة في أي وقت، ويتم حذفها من خوادمنا خلال 30 يوماً.',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('شروط الاستخدام'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () => _openLegal(
                    'شروط الاستخدام',
                    'العروض المنشورة مسؤولية المتاجر المعلنة، ويتحقق المجتمع '
                        'من صلاحيتها بالتصويت. يُمنع نشر عروض وهمية أو مضللة، '
                        'ويُحتفظ بحق إيقاف الحسابات المخالفة. الأسعار بالريال '
                        'السعودي وتشمل ضريبة القيمة المضافة ما لم يُذكر خلاف ذلك.',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: const Text('تواصل مع الدعم'),
                  trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                  onTap: () async {
                    final uri = Uri.parse('mailto:support@deals-sa.app');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    } else {
                      if (mounted) {
                        AppUtils.showSnack(
                            context, 'راسلنا على support@deals-sa.app');
                      }
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined,
                      color: AppColors.ruby),
                  title: const Text('حذف الحساب نهائياً',
                      style: TextStyle(color: AppColors.ruby)),
                  onTap: _confirmDeleteAccount,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'الإصدار 1.0.0+1 • مجتمع التخفيضات والعروض',
              style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? AppColors.darkInkTertiary
                      : AppColors.lightInkTertiary),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
