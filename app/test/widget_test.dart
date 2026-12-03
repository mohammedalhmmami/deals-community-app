import 'package:deals_community/core/models.dart';
import 'package:deals_community/core/utils.dart';
import 'package:deals_community/shared/widgets/deal_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Deal _sampleDeal() => Deal.fromJson({
      'id': 'deal-1',
      'store_id': 'store-1',
      'store': {
        'id': 'store-1',
        'name_ar': 'متجر الاختبار',
        'name_en': 'Test Store',
        'verification_status': 'verified',
        'credibility_score': 4.9,
      },
      'category_id': 'restaurants',
      'title_ar': 'خصم 50% على جميع الوجبات',
      'description_ar': 'عرض تجريبي',
      'terms_ar': 'يسري في المتجر فقط',
      'images': [],
      'deal_type': 'in_store',
      'original_price': 100,
      'discounted_price': 50,
      'discount_percentage': 50,
      'promo_code': 'TEST50',
      'status': 'active',
      'is_featured': true,
      'valid_votes_count': 156,
      'expired_votes_count': 4,
      'distance_meters': 450,
      'district_name': 'حي الياسمين',
      'street_name': 'طريق أنس بن مالك',
      'expires_at':
          DateTime.now().add(const Duration(days: 2)).toIso8601String(),
    });

void main() {
  group('Deal model', () {
    test('parses contract JSON and derives helpers', () {
      final d = _sampleDeal();
      expect(d.titleAr, 'خصم 50% على جميع الوجبات');
      expect(d.store?.verified, isTrue);
      expect(d.store?.credibilityPercent, 98);
      expect(d.distanceText(), '450م');
      expect(d.expiresWithin24h,
          isFalse); // ينتهي بعد يومين — بلا عدّاد حي في الاختبار
      expect(d.trustRatio, closeTo(156 / 160, 0.001));
      expect(d.isInStore, isTrue);
      expect(d.isOnline, isFalse);
    });

    test('distance formats meters and kilometers', () {
      expect(AppUtils.distance(450), '450م');
      expect(AppUtils.distance(2500), '2.5كم');
      expect(AppUtils.distance(null), '');
    });

    test('discount percent is consistent with prices', () {
      final d = _sampleDeal();
      final computed =
          ((1 - d.discountedPrice! / d.originalPrice!) * 100).round();
      expect(computed, d.discountPercentage);
    });

    test('copyWith preserves fields and updates vote', () {
      final d = _sampleDeal().copyWith(saved: true, myVote: 'valid');
      expect(d.saved, isTrue);
      expect(d.myVote, 'valid');
      expect(d.lat, isNull);
      expect(d.discountPercentage, 50);
    });
  });

  group('DealCard widget', () {
    testWidgets('renders title, discount badge and price', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            // البطاقة تعيش داخل قوائم قابلة للتمرير في التطبيق الحقيقي.
            body: ListView(
              children: [DealCard(deal: _sampleDeal())],
            ),
          ),
        ),
      );
      expect(find.text('خصم 50% على جميع الوجبات'), findsOneWidget);
      expect(find.text('خصم 50%'), findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
    });
  });
}
