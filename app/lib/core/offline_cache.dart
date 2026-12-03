import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'config.dart';
import 'models.dart';

/// كاش أوفلاين عبر Hive: العروض المحفوظة/المحملة سابقاً + الأكواد المنسوخة
/// تبقى متاحة دون اتصال، مع بانر "وضع عدم الاتصال" غير الحاجب.
class OfflineCache {
  OfflineCache._();
  static final OfflineCache instance = OfflineCache._();

  late Box<String> _dealsBox;
  late Box<String> _metaBox;
  bool _ready = false;

  Future<void> init() async {
    await Hive.initFlutter();
    _dealsBox = await Hive.openBox<String>(AppConfig.hiveBoxDeals);
    _metaBox = await Hive.openBox<String>(AppConfig.hiveBoxMeta);
    _ready = true;
  }

  bool get ready => _ready;

  Future<void> cacheDeals(String key, List<Deal> deals) async {
    if (!_ready) return;
    await _dealsBox.put(key, jsonEncode(deals.map((d) => d.toJson()).toList()));
    await _metaBox.put('${key}_at', DateTime.now().toIso8601String());
  }

  List<Deal> cachedDeals(String key) {
    if (!_ready) return [];
    final raw = _dealsBox.get(key);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  bool isFresh(String key) {
    final at = _metaBox.get('${key}_at');
    if (at == null) return false;
    final t = DateTime.tryParse(at);
    if (t == null) return false;
    return DateTime.now().difference(t) < AppConfig.cacheTtl;
  }

  Future<void> cacheDealDetail(Deal deal) async {
    if (!_ready) return;
    await _dealsBox.put('deal_${deal.id}', jsonEncode(deal.toJson()));
  }

  Deal? cachedDealDetail(String id) {
    final raw = _dealsBox.get('deal_$id');
    if (raw == null) return null;
    try {
      return Deal.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCopiedCode(String dealId, String code) async {
    if (!_ready) return;
    final raw = _metaBox.get('copied_codes');
    final map = raw == null
        ? <String, dynamic>{}
        : jsonDecode(raw) as Map<String, dynamic>;
    map[dealId] = {
      'code': code,
      'at': DateTime.now().toIso8601String(),
    };
    await _metaBox.put('copied_codes', jsonEncode(map));
  }

  Map<String, dynamic> copiedCodes() {
    final raw = _metaBox.get('copied_codes');
    if (raw == null) return {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> clear() async {
    if (!_ready) return;
    await _dealsBox.clear();
    await _metaBox.clear();
  }

  // ── معرّفات العروض المحفوظة (لاسترداد المحفظة دون الاعتماد على
  // endpoint غير مذكور في العقد) ──────────────────────────────────────
  List<String> savedDealIds() {
    final raw = _metaBox.get('saved_deal_ids');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addSavedDealId(String id) async {
    if (!_ready) return;
    final ids = savedDealIds();
    if (!ids.contains(id)) ids.add(id);
    await _metaBox.put('saved_deal_ids', jsonEncode(ids));
  }

  Future<void> removeSavedDealId(String id) async {
    if (!_ready) return;
    final ids = savedDealIds()..remove(id);
    await _metaBox.put('saved_deal_ids', jsonEncode(ids));
  }
}
