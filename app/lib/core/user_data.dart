import 'dart:convert';
import 'dart:math';
import 'package:hive_flutter/hive_flutter.dart';

/// بيانات المستخدم المحلية (Hive) — كلها حقيقية ومستمرة على الجهاز:
/// مجموعات، مراجعات متاجر، سجل النقاط، سجل أسعار العروض، تنبيهات الأسعار،
/// وسلة المقارنة. تُستخدم عندما لا يوفّر الباكند endpoint مخصصاً؛
/// القيم هنا ليست وهمية: تُبنى من أفعال المستخدم الفعلية وأسعار
/// العروض المشاهَدة فعلياً.
class UserData {
  UserData._();
  static final UserData instance = UserData._();

  late Box<String> _box;
  bool _ready = false;
  bool get ready => _ready;

  static const _kCollections = 'collections';
  static const _kPoints = 'points_ledger';
  static const _kServerPoints = 'server_points_balance';
  static const _kCompare = 'compare_ids';
  static const _kPriceAlerts = 'price_alerts';

  String _reviewsKey(String storeId) => 'reviews_$storeId';
  String _priceKey(String dealId) => 'price_$dealId';

  Future<void> init() async {
    _box = await Hive.openBox<String>('user_data');
    _ready = true;
  }

  List<Map<String, dynamic>> _readList(String key) {
    final raw = _box.get(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => e as Map<String, dynamic>)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> items) =>
      _box.put(key, jsonEncode(items));

  String _newId() =>
      '${DateTime.now().millisecondsSinceEpoch}${Random().nextInt(9999)}';

  // ── المجموعات ──────────────────────────────────────────────────────────
  List<UserCollection> collections() =>
      _readList(_kCollections).map(UserCollection.fromJson).toList();

  Future<UserCollection> createCollection(String name, String icon) async {
    final c = UserCollection(
      id: _newId(),
      name: name.trim(),
      icon: icon,
      dealIds: [],
      createdAt: DateTime.now(),
    );
    final list = _readList(_kCollections)..add(c.toJson());
    await _writeList(_kCollections, list);
    return c;
  }

  Future<void> renameCollection(String id, String name) async {
    final list = _readList(_kCollections);
    for (var i = 0; i < list.length; i++) {
      if (list[i]['id'] == id) list[i]['name'] = name.trim();
    }
    await _writeList(_kCollections, list);
  }

  Future<void> deleteCollection(String id) async {
    final list = _readList(_kCollections)
      ..removeWhere((e) => e['id'] == id);
    await _writeList(_kCollections, list);
  }

  Future<bool> addDealToCollection(String collectionId, String dealId) async {
    final list = _readList(_kCollections);
    for (var i = 0; i < list.length; i++) {
      if (list[i]['id'] == collectionId) {
        final ids = (list[i]['deal_ids'] as List? ?? []).cast<String>();
        if (ids.contains(dealId)) return false;
        ids.add(dealId);
        list[i]['deal_ids'] = ids;
        await _writeList(_kCollections, list);
        return true;
      }
    }
    return false;
  }

  Future<void> removeDealFromCollection(
      String collectionId, String dealId) async {
    final list = _readList(_kCollections);
    for (var i = 0; i < list.length; i++) {
      if (list[i]['id'] == collectionId) {
        final ids = (list[i]['deal_ids'] as List? ?? []).cast<String>()
          ..remove(dealId);
        list[i]['deal_ids'] = ids;
      }
    }
    await _writeList(_kCollections, list);
  }

  bool dealInAnyCollection(String dealId) => collections()
      .any((c) => c.dealIds.contains(dealId));

  // ── مراجعات المتاجر ────────────────────────────────────────────────────
  List<StoreReview> reviewsOf(String storeId) =>
      _readList(_reviewsKey(storeId)).map(StoreReview.fromJson).toList();

  double averageRating(String storeId) {
    final r = reviewsOf(storeId);
    if (r.isEmpty) return 0;
    return r.map((e) => e.rating).reduce((a, b) => a + b) / r.length;
  }

  Future<StoreReview> addReview({
    required String storeId,
    required String storeName,
    required int rating,
    required String text,
    List<String> photoPaths = const [],
  }) async {
    final r = StoreReview(
      id: _newId(),
      storeId: storeId,
      storeName: storeName,
      rating: rating.clamp(1, 5),
      text: text.trim(),
      photoPaths: photoPaths,
      createdAt: DateTime.now(),
    );
    final list = _readList(_reviewsKey(storeId))..add(r.toJson());
    await _writeList(_reviewsKey(storeId), list);
    return r;
  }

  // ── النقاط ────────────────────────────────────────────────────────────
  /// رصيد السيرفر (من /auth/me إن توفّر) يُضاف مرة واحدة فقط لسجل النقاط
  /// حتى لا يتضاعف عند كل فتح للتطبيق.
  Future<void> syncServerBalance(int serverBalance) async {
    if (serverBalance <= 0) return;
    final done = _box.get(_kServerPoints);
    if (done != null) return;
    await _box.put(_kServerPoints, serverBalance.toString());
    final list = _readList(_kPoints)
      ..add(PointEntry(
        id: _newId(),
        action: 'server',
        label: 'رصيدك من حسابك',
        points: serverBalance,
        createdAt: DateTime.now(),
      ).toJson());
    await _writeList(_kPoints, list);
  }

  int pointsBalance() => _readList(_kPoints)
      .map((e) => (e['points'] as num?)?.toInt() ?? 0)
      .fold(0, (a, b) => a + b);

  List<PointEntry> pointsLedger() =>
      _readList(_kPoints).map(PointEntry.fromJson).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// منح نقاط لفعل حقيقي؛ يمنع التكرار لنفس الفعل على نفس العرض
  /// (لا نقاط مكررة من ضغطات متكررة).
  Future<bool> award({
    required String action,
    required String label,
    required int points,
    String? dealId,
  }) async {
    final list = _readList(_kPoints);
    if (dealId != null &&
        list.any((e) => e['action'] == action && e['deal_id'] == dealId)) {
      return false;
    }
    list.add(PointEntry(
      id: _newId(),
      action: action,
      label: label,
      points: points,
      dealId: dealId,
      createdAt: DateTime.now(),
    ).toJson());
    await _writeList(_kPoints, list);
    return true;
  }

  // ── سجل أسعار العروض ──────────────────────────────────────────────────
  /// يسجّل السعر المشاهَد فعلياً عند فتح تفاصيل العرض؛ يُسجَّل فقط
  /// عند تغيّر السعر أو مرور 24 ساعة على آخر نقطة.
  Future<void> recordPrice(String dealId, double price) async {
    final history = priceHistory(dealId);
    if (shouldRecordPrice(
        history.isEmpty ? null : history.last, price, DateTime.now())) {
      history.add(PricePoint(price: price, at: DateTime.now()));
      await _writeList(
          _priceKey(dealId), history.map((e) => e.toJson()).toList());
    }
  }

  List<PricePoint> priceHistory(String dealId) =>
      _readList(_priceKey(dealId)).map(PricePoint.fromJson).toList()
        ..sort((a, b) => a.at.compareTo(b.at));

  double? priceDrop(String dealId) {
    final h = priceHistory(dealId);
    if (h.length < 2) return null;
    return h.first.price - h.last.price;
  }

  // ── تنبيهات انخفاض السعر ──────────────────────────────────────────────
  List<PriceAlert> priceAlerts() =>
      _readList(_kPriceAlerts).map(PriceAlert.fromJson).toList();

  bool hasPriceAlert(String dealId) =>
      priceAlerts().any((a) => a.dealId == dealId && !a.triggered);

  Future<void> setPriceAlert(String dealId, double threshold) async {
    final list = _readList(_kPriceAlerts)
      ..removeWhere((e) => e['deal_id'] == dealId);
    list.add(PriceAlert(
      dealId: dealId,
      threshold: threshold,
      createdAt: DateTime.now(),
    ).toJson());
    await _writeList(_kPriceAlerts, list);
  }

  Future<void> removePriceAlert(String dealId) async {
    final list = _readList(_kPriceAlerts)
      ..removeWhere((e) => e['deal_id'] == dealId);
    await _writeList(_kPriceAlerts, list);
  }

  /// عند فتح عرض: إن انخفض سعره الحالي عن حد التنبيه، يُعلَّم كمُفعَّل
  /// ويُعاد true ليُعرض إشعار داخل التطبيق.
  Future<bool> checkPriceAlert(String dealId, double currentPrice) async {
    final list = _readList(_kPriceAlerts);
    var fired = false;
    for (var i = 0; i < list.length; i++) {
      if (list[i]['deal_id'] == dealId &&
          list[i]['triggered'] != true &&
          currentPrice < (list[i]['threshold'] as num).toDouble()) {
        list[i]['triggered'] = true;
        fired = true;
      }
    }
    if (fired) await _writeList(_kPriceAlerts, list);
    return fired;
  }

  // ── سلة المقارنة (حتى 3 عروض) ──────────────────────────────────────────
  List<String> compareIds() {
    final raw = _box.get(_kCompare);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> toggleCompare(String dealId) async {
    final ids = compareIds();
    if (ids.contains(dealId)) {
      ids.remove(dealId);
    } else {
      if (ids.length >= 3) return false;
      ids.add(dealId);
    }
    await _box.put(_kCompare, jsonEncode(ids));
    return true;
  }

  Future<void> clearCompare() async => _box.put(_kCompare, '[]');
}

/// هل تُسجَّل نقطة سعر جديدة؟ دالة نقية قابلة للاختبار.
bool shouldRecordPrice(PricePoint? last, double price, DateTime now) {
  if (last == null) return true;
  if (last.price != price) return true;
  return now.difference(last.at).inHours >= 24;
}

class UserCollection {
  final String id;
  final String name;
  final String icon;
  final List<String> dealIds;
  final int? dealsCount;
  final DateTime createdAt;
  const UserCollection({
    required this.id,
    required this.name,
    required this.icon,
    required this.dealIds,
    this.dealsCount,
    required this.createdAt,
  });

  /// عدد العروض للعرض: من السيرفر (deals_count) أو من القائمة المحلية.
  int get count => dealsCount ?? dealIds.length;
  factory UserCollection.fromJson(Map<String, dynamic> j) => UserCollection(
        id: j['id'].toString(),
        name: j['name'] ?? '',
        icon: j['icon'] ?? 'folder',
        dealIds:
            (j['deal_ids'] as List?)?.map((e) => e.toString()).toList() ?? [],
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
      );

  /// من سيرفر v2: {id, name_ar, description, is_public, deals_count}.
  factory UserCollection.fromServer(Map<String, dynamic> j) {
    return UserCollection(
      id: j['id'].toString(),
      name: j['name_ar'] ?? j['name'] ?? '',
      icon: 'folder',
      dealIds: const [],
      dealsCount: (j['deals_count'] as num?)?.toInt(),
      createdAt:
          DateTime.tryParse(j['created_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'deal_ids': dealIds,
        'created_at': createdAt.toIso8601String(),
      };
}

/// تسمية عربية لفعل نقاط السيرفر (vote_valid, save, share, review...).
String pointsActionLabel(String action) => switch (action) {
      'vote_valid' => 'تصويت بأن العرض فعّال',
      'vote' => 'تصويت بأن العرض فعّال',
      'save' => 'حفظ عرض',
      'share' => 'مشاركة عرض',
      'review' => 'تقييم متجر',
      'price_drop' => 'تنبيه انخفاض سعر تحقق',
      'copy_code' => 'نسخ كود خصم',
      _ => action,
    };

class StoreReview {
  final String id;
  final String storeId;
  final String storeName;
  final int rating;
  final String text;
  final List<String> photoPaths;
  final DateTime createdAt;
  const StoreReview({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.rating,
    required this.text,
    required this.photoPaths,
    required this.createdAt,
  });
  factory StoreReview.fromJson(Map<String, dynamic> j) => StoreReview(
        id: j['id'].toString(),
        storeId: j['store_id'].toString(),
        storeName: j['store_name'] ?? '',
        rating: ((j['rating'] ?? 5) as num).toInt(),
        text: j['content'] ?? j['text'] ?? '',
        photoPaths: ((j['photos'] ?? j['photo_paths']) as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
      );

  /// من سيرفر v2: {id, store_id, user_id, rating, content, photos, created_at}.
  factory StoreReview.fromServer(
          Map<String, dynamic> j, String storeId, String storeName) =>
      StoreReview.fromJson({
        ...j,
        'store_id': j['store_id'] ?? storeId,
        'store_name': j['store_name'] ?? storeName,
      });
  Map<String, dynamic> toJson() => {
        'id': id,
        'store_id': storeId,
        'store_name': storeName,
        'rating': rating,
        'text': text,
        'photo_paths': photoPaths,
        'created_at': createdAt.toIso8601String(),
      };
}

class PointEntry {
  final String id;
  final String action;
  final String label;
  final int points;
  final String? dealId;
  final DateTime createdAt;
  const PointEntry({
    required this.id,
    required this.action,
    required this.label,
    required this.points,
    this.dealId,
    required this.createdAt,
  });
  factory PointEntry.fromJson(Map<String, dynamic> j) => PointEntry(
        id: j['id'].toString(),
        action: j['action'] ?? '',
        label: j['label'] ?? '',
        points: ((j['points'] ?? 0) as num).toInt(),
        dealId: j['deal_id'],
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
      );

  /// من سيرفر v2: {id, action_type, points, deal_id, store_id, created_at}.
  factory PointEntry.fromServer(Map<String, dynamic> j) {
    final action = j['action_type']?.toString() ?? '';
    return PointEntry(
      id: j['id'].toString(),
      action: action,
      label: pointsActionLabel(action),
      points: ((j['points'] ?? 0) as num).toInt(),
      dealId: j['deal_id']?.toString(),
      createdAt:
          DateTime.tryParse(j['created_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action,
        'label': label,
        'points': points,
        'deal_id': dealId,
        'created_at': createdAt.toIso8601String(),
      };
}

class PricePoint {
  final double price;
  final DateTime at;
  const PricePoint({required this.price, required this.at});
  factory PricePoint.fromJson(Map<String, dynamic> j) => PricePoint(
        price: (j['price'] as num).toDouble(),
        at: DateTime.tryParse(j['at']?.toString() ?? '') ?? DateTime.now(),
      );
  Map<String, dynamic> toJson() =>
      {'price': price, 'at': at.toIso8601String()};
}

class PriceAlert {
  final String dealId;
  final double threshold;
  final DateTime createdAt;
  final bool triggered;
  const PriceAlert({
    required this.dealId,
    required this.threshold,
    required this.createdAt,
    this.triggered = false,
  });
  factory PriceAlert.fromJson(Map<String, dynamic> j) => PriceAlert(
        dealId: j['deal_id'].toString(),
        threshold: (j['threshold'] as num).toDouble(),
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
        triggered: j['triggered'] == true,
      );
  Map<String, dynamic> toJson() => {
        'deal_id': dealId,
        'threshold': threshold,
        'created_at': createdAt.toIso8601String(),
        'triggered': triggered,
      };
}
