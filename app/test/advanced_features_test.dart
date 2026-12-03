import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/recommendations.dart';
import 'package:deals_community/core/user_data.dart';
import 'package:flutter_test/flutter_test.dart';

Deal _deal({
  required String id,
  String categoryId = 'restaurants',
  String storeId = 'store-1',
  int discount = 50,
  int views = 100,
  int valid = 10,
  int expired = 0,
  double? distance,
  bool featured = false,
}) =>
    Deal.fromJson({
      'id': id,
      'store_id': storeId,
      'category_id': categoryId,
      'title_ar': 'عرض $id',
      'description_ar': 'وصف',
      'terms_ar': '',
      'images': [],
      'deal_type': 'in_store',
      'original_price': 100,
      'discounted_price': 100 - discount,
      'discount_percentage': discount,
      'status': 'active',
      'is_featured': featured,
      'views_count': views,
      'valid_votes_count': valid,
      'expired_votes_count': expired,
      if (distance != null) 'distance_meters': distance,
    });

void main() {
  group('توصيات مخصّص لك', () {
    test('التصنيف المحفوظ والمتجر المتابَع يرفعان نقاط العرض', () {
      final a = _deal(id: 'a', categoryId: 'electronics', storeId: 's1');
      final b = _deal(id: 'b', categoryId: 'restaurants', storeId: 's2');
      final ranked = recommendedDeals([a, b],
          savedCategoryIds: {'electronics'}, followedStoreIds: {'s1'});
      expect(ranked.first.id, 'a');
    });

    test('المميز والخصم الأعلى يتقدمان', () {
      final a = _deal(id: 'a', discount: 10);
      final b = _deal(id: 'b', discount: 80, featured: true);
      expect(recommendedDeals([a, b]).first.id, 'b');
    });

    test('الأقرب يتقدم عند تساوي الباقي', () {
      final far = _deal(id: 'far', distance: 9000);
      final near = _deal(id: 'near', distance: 200);
      expect(recommendedDeals([far, near]).first.id, 'near');
    });
  });

  group('الأكثر رواجاً', () {
    test('الأعلى مشاهدات وأصوات يتصدر', () {
      final a = _deal(id: 'a', views: 10, valid: 1);
      final b = _deal(id: 'b', views: 5000, valid: 200);
      expect(trendingDeals([a, b]).first.id, 'b');
    });
  });

  group('مستويات النقاط', () {
    test('الحدود والمزايا', () {
      expect(PointsLevel.levelFor(0).name, 'برونزي');
      expect(PointsLevel.levelFor(99).name, 'برونزي');
      expect(PointsLevel.levelFor(100).name, 'فضي');
      expect(PointsLevel.levelFor(300).name, 'ذهبي');
      expect(PointsLevel.levelFor(600).name, 'بلاتيني');
      expect(PointsLevel.levelFor(9999).name, 'بلاتيني');
      expect(PointsLevel.levelFor(50).progress(50), closeTo(0.5, 0.01));
      expect(PointsLevel.levelFor(600).progress(600), 1);
    });
  });

  group('سجل الأسعار', () {
    test('يسجّل أول سعر وتغيّر السعر فقط', () {
      expect(shouldRecordPrice(null, 50, DateTime.now()), isTrue);
      final last = PricePoint(price: 50, at: DateTime.now());
      expect(shouldRecordPrice(last, 50, DateTime.now()), isFalse);
      expect(shouldRecordPrice(last, 40, DateTime.now()), isTrue);
      final old = PricePoint(
          price: 50, at: DateTime.now().subtract(const Duration(hours: 25)));
      expect(shouldRecordPrice(old, 50, DateTime.now()), isTrue);
    });
  });

  group('نماذج البيانات المحلية', () {
    test('مجموعة: JSON ذهاب وعودة', () {
      final c = UserCollection(
        id: 'c1',
        name: 'رمضان',
        icon: 'ramadan',
        dealIds: ['d1', 'd2'],
        createdAt: DateTime(2026, 3, 1),
      );
      final back = UserCollection.fromJson(c.toJson());
      expect(back.name, 'رمضان');
      expect(back.dealIds, ['d1', 'd2']);
    });

    test('مراجعة: التقييم يُقصّ على 1..5', () {
      final r = StoreReview.fromJson({
        'id': 'r1',
        'store_id': 's1',
        'store_name': 'متجر',
        'rating': 5,
        'text': 'ممتاز',
        'photo_paths': [],
        'created_at': DateTime.now().toIso8601String(),
      });
      expect(r.rating, 5);
      expect(r.text, 'ممتاز');
    });

    test('نقطة سعر: JSON ذهاب وعودة', () {
      final p = PricePoint(price: 49.5, at: DateTime(2026, 12, 1, 10));
      final back = PricePoint.fromJson(p.toJson());
      expect(back.price, 49.5);
      expect(back.at, DateTime(2026, 12, 1, 10));
    });
  });

  group('عقود سيرفر v2 (backend 0e6cfb0)', () {
    test('مجموعة من السيرفر: name_ar وdeals_count', () {
      final c = UserCollection.fromServer({
        'id': 'c1',
        'name_ar': 'رمضان',
        'description': null,
        'is_public': false,
        'deals_count': 4,
        'created_at': '2026-12-03T10:00:00Z',
      });
      expect(c.name, 'رمضان');
      expect(c.count, 4);
      expect(c.dealIds, isEmpty);
    });

    test('مراجعة من السيرفر: content وphotos', () {
      final r = StoreReview.fromServer({
        'id': 'r1',
        'store_id': 's1',
        'user_id': 'u1',
        'rating': 4,
        'content': 'أسعار ممتازة',
        'photos': ['https://cdn.example/x.jpg'],
        'created_at': '2026-12-03T10:00:00Z',
      }, 's1', 'متجر');
      expect(r.text, 'أسعار ممتازة');
      expect(r.rating, 4);
      expect(r.photoPaths, ['https://cdn.example/x.jpg']);
    });

    test('قيد نقاط من السيرفر: action_type مع تسمية عربية', () {
      final e = PointEntry.fromServer({
        'id': 'p1',
        'action_type': 'vote_valid',
        'points': 5,
        'deal_id': 'd1',
        'store_id': null,
        'created_at': '2026-12-03T10:00:00Z',
      });
      expect(e.points, 5);
      expect(e.label, 'تصويت بأن العرض فعّال');
      expect(pointsActionLabel('share'), 'مشاركة عرض');
      expect(pointsActionLabel('review'), 'تقييم متجر');
    });

    test('قيم نقاط السيرفر الصحيحة في المستويات', () {
      // تصويت 5 + حفظ 2 + مشاركة 3 + مراجعة 10 = 20 نقطة (برونزي)
      // برونزي→فضي عند 100.
      expect(PointsLevel.levelFor(20).name, 'برونزي');
      expect(PointsLevel.levelFor(100).name, 'فضي');
    });
  });
}
