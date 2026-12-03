/// نماذج البيانات — مطابقة لعقد الباكند (schema في database/migrations).
class City {
  final String id;
  final String nameAr;
  final String nameEn;
  final double lat;
  final double lng;
  const City({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.lat,
    required this.lng,
  });
  factory City.fromJson(Map<String, dynamic> j) => City(
        id: j['id'].toString(),
        nameAr: j['name_ar'] ?? j['nameAr'] ?? '',
        nameEn: j['name_en'] ?? j['nameEn'] ?? '',
        lat: (j['lat'] ?? j['center_lat'] ?? 24.7136).toDouble(),
        lng: (j['lng'] ?? j['center_lng'] ?? 46.6753).toDouble(),
      );
  String name(bool ar) => ar ? nameAr : nameEn;
}

class District {
  final String id;
  final String cityId;
  final String nameAr;
  final String nameEn;
  const District({
    required this.id,
    required this.cityId,
    required this.nameAr,
    required this.nameEn,
  });
  factory District.fromJson(Map<String, dynamic> j) => District(
        id: j['id'].toString(),
        cityId: (j['city_id'] ?? j['cityId'] ?? '').toString(),
        nameAr: j['name_ar'] ?? j['nameAr'] ?? '',
        nameEn: j['name_en'] ?? j['nameEn'] ?? '',
      );
  String name(bool ar) => ar ? nameAr : nameEn;
}

class Category {
  final String id;
  final String nameAr;
  final String nameEn;
  final String iconName;
  final String colorHex;
  const Category({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.iconName,
    required this.colorHex,
  });
  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'].toString(),
        nameAr: j['name_ar'] ?? j['nameAr'] ?? '',
        nameEn: j['name_en'] ?? j['nameEn'] ?? '',
        iconName: j['icon_name'] ?? j['iconName'] ?? 'local_offer',
        colorHex: j['color_hex'] ?? j['colorHex'] ?? '#006C35',
      );
  String name(bool ar) => ar ? nameAr : nameEn;
}

class Store {
  final String id;
  final String nameAr;
  final String nameEn;
  final String? logoUrl;
  final String? coverUrl;
  final bool verified;
  final List<String> badges;
  final double credibilityScore;
  const Store({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    this.logoUrl,
    this.coverUrl,
    this.verified = false,
    this.badges = const [],
    this.credibilityScore = 5.0,
  });
  factory Store.fromJson(Map<String, dynamic> j) => Store(
        id: j['id'].toString(),
        nameAr: j['name_ar'] ?? j['nameAr'] ?? '',
        nameEn: j['name_en'] ?? j['nameEn'] ?? '',
        logoUrl: j['logo_url'] ?? j['logoUrl'],
        coverUrl: j['cover_url'] ?? j['coverUrl'],
        verified:
            j['verification_status'] == 'verified' || j['verified'] == true,
        badges: (j['badges'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        credibilityScore:
            (j['credibility_score'] ?? j['credibilityScore'] ?? 5.0).toDouble(),
      );
  String name(bool ar) => ar ? nameAr : nameEn;
  int get credibilityPercent =>
      (credibilityScore / 5 * 100).round().clamp(0, 100);
}

class Branch {
  final String id;
  final String nameAr;
  final String cityId;
  final String districtName;
  final String streetName;
  final String address;
  final double lat;
  final double lng;
  final double? distanceMeters;
  const Branch({
    required this.id,
    required this.nameAr,
    required this.cityId,
    required this.districtName,
    required this.streetName,
    required this.address,
    required this.lat,
    required this.lng,
    this.distanceMeters,
  });
  factory Branch.fromJson(Map<String, dynamic> j) => Branch(
        id: j['id'].toString(),
        nameAr: j['branch_name_ar'] ?? j['branchNameAr'] ?? j['name_ar'] ?? '',
        cityId: (j['city_id'] ?? j['cityId'] ?? '').toString(),
        districtName: j['district_name'] ?? j['districtName'] ?? '',
        streetName: j['street_name_ar'] ?? j['streetNameAr'] ?? '',
        address: j['formatted_address'] ?? j['address'] ?? '',
        lat: (j['lat'] ?? 24.7136).toDouble(),
        lng: (j['lng'] ?? 46.6753).toDouble(),
        distanceMeters:
            (j['distance_meters'] ?? j['distanceMeters'])?.toDouble(),
      );
}

class Deal {
  final String id;
  final String storeId;
  final Store? store;
  final String categoryId;
  final String titleAr;
  final String descriptionAr;
  final String termsAr;
  final List<String> images;
  final String dealType; // in_store | online | both
  final double? originalPrice;
  final double? discountedPrice;
  final int discountPercentage;
  final String? promoCode;
  final String? qrValue;
  final String? externalUrl;
  final List<String> tags;
  final String status;
  final bool isFeatured;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final int viewsCount;
  final int codeCopiesCount;
  final int validVotes;
  final int expiredVotes;
  final double? distanceMeters;
  final double? lat;
  final double? lng;
  final String? districtName;
  final String? streetName;
  final bool saved;
  final String? myVote;

  const Deal({
    required this.id,
    required this.storeId,
    this.store,
    required this.categoryId,
    required this.titleAr,
    required this.descriptionAr,
    required this.termsAr,
    this.images = const [],
    required this.dealType,
    this.originalPrice,
    this.discountedPrice,
    required this.discountPercentage,
    this.promoCode,
    this.qrValue,
    this.externalUrl,
    this.tags = const [],
    required this.status,
    this.isFeatured = false,
    this.startsAt,
    this.expiresAt,
    this.viewsCount = 0,
    this.codeCopiesCount = 0,
    this.validVotes = 0,
    this.expiredVotes = 0,
    this.distanceMeters,
    this.lat,
    this.lng,
    this.districtName,
    this.streetName,
    this.saved = false,
    this.myVote,
  });

  factory Deal.fromJson(Map<String, dynamic> j) => Deal(
        id: j['id'].toString(),
        storeId: (j['store_id'] ?? j['storeId'] ?? '').toString(),
        store: j['store'] is Map
            ? Store.fromJson(j['store'] as Map<String, dynamic>)
            : null,
        categoryId: (j['category_id'] ?? j['categoryId'] ?? '').toString(),
        titleAr: j['title_ar'] ?? j['titleAr'] ?? '',
        descriptionAr: j['description_ar'] ?? j['descriptionAr'] ?? '',
        termsAr: j['terms_ar'] ?? j['termsAr'] ?? '',
        images: (j['images'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        dealType: j['deal_type'] ?? j['dealType'] ?? 'in_store',
        originalPrice: (j['original_price'] ?? j['originalPrice'])?.toDouble(),
        discountedPrice:
            (j['discounted_price'] ?? j['discountedPrice'])?.toDouble(),
        discountPercentage:
            ((j['discount_percentage'] ?? j['discountPercentage'] ?? 0) as num)
                .toInt(),
        promoCode: j['promo_code'] ?? j['promoCode'],
        qrValue: j['qr_barcode_value'] ?? j['qrValue'],
        externalUrl: j['external_url'] ?? j['externalUrl'],
        tags:
            (j['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        status: j['status'] ?? 'active',
        isFeatured: j['is_featured'] ?? j['isFeatured'] ?? false,
        startsAt: j['starts_at'] != null
            ? DateTime.tryParse(j['starts_at'].toString())
            : null,
        expiresAt: j['expires_at'] != null
            ? DateTime.tryParse(j['expires_at'].toString())
            : null,
        viewsCount: ((j['views_count'] ?? j['viewsCount'] ?? 0) as num).toInt(),
        codeCopiesCount:
            ((j['code_copies_count'] ?? j['codeCopiesCount'] ?? 0) as num)
                .toInt(),
        validVotes:
            ((j['valid_votes_count'] ?? j['validVotes'] ?? 0) as num).toInt(),
        expiredVotes:
            ((j['expired_votes_count'] ?? j['expiredVotes'] ?? 0) as num)
                .toInt(),
        distanceMeters:
            (j['distance_meters'] ?? j['distanceMeters'])?.toDouble(),
        lat: (j['lat'] ?? j['branch_lat'])?.toDouble(),
        lng: (j['lng'] ?? j['branch_lng'])?.toDouble(),
        districtName: j['district_name'] ?? j['districtName'],
        streetName: j['street_name'] ?? j['streetName'],
        saved: j['saved'] == true,
        myVote: j['my_vote'] ?? j['myVote'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'store_id': storeId,
        'category_id': categoryId,
        'title_ar': titleAr,
        'description_ar': descriptionAr,
        'terms_ar': termsAr,
        'images': images,
        'deal_type': dealType,
        'original_price': originalPrice,
        'discounted_price': discountedPrice,
        'discount_percentage': discountPercentage,
        'promo_code': promoCode,
        'qr_barcode_value': qrValue,
        'external_url': externalUrl,
        'tags': tags,
        'status': status,
        'is_featured': isFeatured,
        'starts_at': startsAt?.toIso8601String(),
        'expires_at': expiresAt?.toIso8601String(),
        'views_count': viewsCount,
        'code_copies_count': codeCopiesCount,
        'valid_votes_count': validVotes,
        'expired_votes_count': expiredVotes,
        'distance_meters': distanceMeters,
        'lat': lat,
        'lng': lng,
        'district_name': districtName,
        'street_name': streetName,
      };

  bool get isOnline => dealType == 'online' || dealType == 'both';
  bool get isInStore => dealType == 'in_store' || dealType == 'both';
  bool get expiresWithin24h =>
      expiresAt != null &&
      expiresAt!.difference(DateTime.now()).inHours < 24 &&
      expiresAt!.isAfter(DateTime.now());
  int get totalVotes => validVotes + expiredVotes;
  double get trustRatio => totalVotes == 0 ? 1.0 : validVotes / totalVotes;

  String distanceText() {
    final d = distanceMeters;
    if (d == null) return '';
    if (d < 1000) return '${d.round()}م';
    return '${(d / 1000).toStringAsFixed(1)}كم';
  }

  Deal copyWith(
          {bool? saved, String? myVote, int? validVotes, int? expiredVotes}) =>
      Deal(
        id: id,
        storeId: storeId,
        store: store,
        categoryId: categoryId,
        titleAr: titleAr,
        descriptionAr: descriptionAr,
        termsAr: termsAr,
        images: images,
        dealType: dealType,
        originalPrice: originalPrice,
        discountedPrice: discountedPrice,
        discountPercentage: discountPercentage,
        promoCode: promoCode,
        qrValue: qrValue,
        externalUrl: externalUrl,
        tags: tags,
        status: status,
        isFeatured: isFeatured,
        startsAt: startsAt,
        expiresAt: expiresAt,
        viewsCount: viewsCount,
        codeCopiesCount: codeCopiesCount,
        validVotes: validVotes ?? this.validVotes,
        expiredVotes: expiredVotes ?? this.expiredVotes,
        distanceMeters: distanceMeters,
        lat: lat,
        lng: lng,
        districtName: districtName,
        streetName: streetName,
        saved: saved ?? this.saved,
        myVote: myVote ?? this.myVote,
      );
}

class DealComment {
  final String id;
  final String userId;
  final String userName;
  final String? avatarUrl;
  final String content;
  final DateTime createdAt;
  const DealComment({
    required this.id,
    required this.userId,
    required this.userName,
    this.avatarUrl,
    required this.content,
    required this.createdAt,
  });
  factory DealComment.fromJson(Map<String, dynamic> j) => DealComment(
        id: j['id'].toString(),
        userId: (j['user_id'] ?? j['userId'] ?? '').toString(),
        userName: j['user_name'] ?? j['userName'] ?? j['full_name'] ?? 'مستخدم',
        avatarUrl: j['avatar_url'] ?? j['avatarUrl'],
        content: j['content'] ?? '',
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}

class SmartAlert {
  final String id;
  final String alertType; // keyword | store | category
  final String? keyword;
  final String? targetId;
  final int? minDiscount;
  final String? cityId;
  final bool isActive;
  const SmartAlert({
    required this.id,
    required this.alertType,
    this.keyword,
    this.targetId,
    this.minDiscount,
    this.cityId,
    this.isActive = true,
  });
  factory SmartAlert.fromJson(Map<String, dynamic> j) => SmartAlert(
        id: j['id'].toString(),
        alertType: j['alert_type'] ?? j['alertType'] ?? 'keyword',
        keyword: j['keyword'],
        targetId: (j['target_id'] ?? j['targetId'])?.toString(),
        minDiscount:
            ((j['min_discount_percentage'] ?? j['minDiscount']) as num?)
                ?.toInt(),
        cityId: (j['city_id'] ?? j['cityId'])?.toString(),
        isActive: j['is_active'] ?? j['isActive'] ?? true,
      );
  Map<String, dynamic> toJson() => {
        'alert_type': alertType,
        'keyword': keyword,
        'target_id': targetId,
        'min_discount_percentage': minDiscount,
        'city_id': cityId,
        'is_active': isActive,
      };
}

class AppUser {
  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final String role;
  final int pointsBalance;
  final String referralCode;
  final String? avatarUrl;
  const AppUser({
    required this.id,
    required this.fullName,
    this.email,
    this.phone,
    required this.role,
    this.pointsBalance = 0,
    required this.referralCode,
    this.avatarUrl,
  });
  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'].toString(),
        fullName: j['full_name'] ?? j['fullName'] ?? '',
        email: j['email'],
        phone: j['phone'],
        role: j['role'] ?? 'shopper',
        pointsBalance:
            ((j['points_balance'] ?? j['pointsBalance'] ?? 0) as num).toInt(),
        referralCode: j['referral_code'] ?? j['referralCode'] ?? '',
        avatarUrl: j['avatar_url'] ?? j['avatarUrl'],
      );
  bool get isMerchant => role == 'merchant';
  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'role': role,
        'points_balance': pointsBalance,
        'referral_code': referralCode,
        'avatar_url': avatarUrl,
      };
}
