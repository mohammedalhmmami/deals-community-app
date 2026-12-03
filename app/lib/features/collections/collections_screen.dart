import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/api_service.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:deals_community/shared/widgets/glass_card.dart';
import 'package:deals_community/shared/widgets/states.dart';

/// «مجموعاتي»: قوائم ينشئها المستخدم (رمضان، إلكترونيات…) ويضيف
/// إليها عروضاً — CRUD كامل محفوظ محلياً في Hive.
class CollectionsScreen extends ConsumerStatefulWidget {
  const CollectionsScreen({super.key});

  @override
  ConsumerState<CollectionsScreen> createState() => _CollectionsScreenState();
}

const _collectionIcons = <String, IconData>{
  'folder': Icons.folder_outlined,
  'ramadan': Icons.nightlight_round,
  'electronics': Icons.devices_outlined,
  'food': Icons.restaurant_outlined,
  'fashion': Icons.checkroom_outlined,
  'travel': Icons.flight_outlined,
  'gift': Icons.card_giftcard_outlined,
  'star': Icons.star_outlined,
};

class _CollectionsScreenState extends ConsumerState<CollectionsScreen> {
  List<UserCollection> _list = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  /// السيرفر أولاً (GET /collections — يتطلب دخولاً)؛
  /// الضيف أو دون اتصال يرى مجموعاته المحلية في Hive.
  Future<void> _reload() async {
    try {
      final server = await ApiService.instance.listCollections();
      if (!mounted) return;
      setState(() => _list = server);
    } catch (_) {
      if (!mounted) return;
      setState(() => _list = UserData.instance.collections());
    }
  }

  Future<void> _create() async {
    final nameCtrl = TextEditingController();
    var icon = 'folder';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('مجموعة جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'اسم المجموعة — مثلاً: رمضان',
                ),
              ),
              const SizedBox(height: 16),
              const Text('الأيقونة'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final e in _collectionIcons.entries)
                    ChoiceChip(
                      label: Icon(e.value, size: 20),
                      selected: icon == e.key,
                      onSelected: (_) => setSheet(() => icon = e.key),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await ApiService.instance.createCollectionServer(nameCtrl.text);
      } catch (_) {
        await UserData.instance.createCollection(nameCtrl.text, icon);
      }
      _reload();
      AppUtils.showSnack(context, 'تم إنشاء المجموعة');
    }
  }

  Future<void> _rename(UserCollection c) async {
    final ctrl = TextEditingController(text: c.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية المجموعة'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      try {
        await ApiService.instance.renameCollectionServer(c.id, ctrl.text);
      } catch (_) {
        await UserData.instance.renameCollection(c.id, ctrl.text);
      }
      _reload();
    }
  }

  Future<void> _delete(UserCollection c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف "${c.name}"؟'),
        content: const Text('ستُحذف المجموعة فقط، وتبقى العروض محفوظة.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.ruby),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ApiService.instance.deleteCollectionServer(c.id);
      } catch (_) {
        await UserData.instance.deleteCollection(c.id);
      }
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('مجموعاتي')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add_outlined),
        label: const Text('مجموعة جديدة'),
      ),
      body: _list.isEmpty
          ? EmptyState(
              icon: Icons.folder_outlined,
              title: 'لا مجموعات بعد',
              subtitle:
                  'أنشئ مجموعات مثل «رمضان» أو «إلكترونيات» ورتّب عروضك فيها',
              actionLabel: 'إنشاء أول مجموعة',
              onAction: _create,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final c = _list[i];
                return GlassCard(
                  onTap: () async {
                    await context.push('/collections/${c.id}');
                    _reload();
                  },
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: AppColors.emeraldGradient,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Icon(
                          _collectionIcons[c.icon] ?? Icons.folder_outlined,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name, style: theme.textTheme.titleMedium),
                            Text(
                              '${c.count} عرض',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textTheme.bodySmall?.color),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'rename') _rename(c);
                          if (v == 'delete') _delete(c);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'rename', child: Text('إعادة تسمية')),
                          PopupMenuItem(
                              value: 'delete', child: Text('حذف')),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// تفاصيل مجموعة: عروضها مع إزالة أي عرض منها.
class CollectionDetailScreen extends ConsumerStatefulWidget {
  final String collectionId;
  const CollectionDetailScreen({super.key, required this.collectionId});

  @override
  ConsumerState<CollectionDetailScreen> createState() =>
      _CollectionDetailScreenState();
}

class _CollectionDetailScreenState
    extends ConsumerState<CollectionDetailScreen> {
  late Future<List<Deal>> _dealsFuture;

  @override
  void initState() {
    super.initState();
    _dealsFuture = _load();
  }

  Future<List<Deal>> _load() async {
    // السيرفر أولاً (GET /collections/:id/deals)؛ بديل محلي عند الفشل.
    try {
      return await ApiService.instance.collectionDeals(widget.collectionId);
    } catch (_) {
      final c = UserData.instance
          .collections()
          .where((e) => e.id == widget.collectionId)
          .firstOrNull;
      if (c == null) return [];
      final out = <Deal>[];
      for (final id in c.dealIds) {
        try {
          out.add(await ApiService.instance.dealDetail(id));
        } catch (_) {}
      }
      return out;
    }
  }

  void _refresh() => setState(() => _dealsFuture = _load());

  @override
  Widget build(BuildContext context) {
    final c = UserData.instance
        .collections()
        .where((e) => e.id == widget.collectionId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(c?.name ?? 'المجموعة')),
      body: FutureBuilder<List<Deal>>(
        future: _dealsFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const DealListShimmer();
          }
          if (snap.hasError) {
            return ErrorState(
                message: snap.error.toString(), onRetry: _refresh);
          }
          final deals = snap.data ?? [];
          if (deals.isEmpty) {
            return EmptyState(
              icon: Icons.folder_outlined,
              title: 'المجموعة فارغة',
              subtitle:
                  'أضف عروضاً إليها من زر «أضف إلى مجموعة» في تفاصيل أي عرض',
              actionLabel: 'استكشف العروض',
              onAction: () => context.go('/search'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: deals.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final d = deals[i];
              return Column(
                children: [
                  DealCard(
                    deal: d,
                    onTap: () => context.push('/deals/${d.id}'),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () async {
                        try {
                          await ApiService.instance
                              .removeDealFromCollectionServer(
                                  widget.collectionId, d.id);
                        } catch (_) {
                          await UserData.instance.removeDealFromCollection(
                              widget.collectionId, d.id);
                        }
                        _refresh();
                      },
                      icon: const Icon(Icons.remove_circle_outline, size: 16),
                      label: const Text('إزالة من المجموعة'),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
