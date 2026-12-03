import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// أدوات مساعدة: تنسيق أسعار/مسافات، و Haptics عند نسخ الكود والتصويت.
abstract final class AppUtils {
  static final NumberFormat _sar =
      NumberFormat.currency(locale: 'ar_SA', symbol: 'ر.س ', decimalDigits: 0);
  static final NumberFormat _sarEn =
      NumberFormat.currency(locale: 'en_US', symbol: 'SAR ', decimalDigits: 0);

  static String price(double? value, {bool arabic = true}) {
    if (value == null) return '';
    return (arabic ? _sar : _sarEn).format(value);
  }

  static String distance(double? meters) {
    if (meters == null) return '';
    if (meters < 1000) return '${meters.round()}م';
    return '${(meters / 1000).toStringAsFixed(1)}كم';
  }

  static String timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'قبل ${diff.inHours} ساعة';
    return 'قبل ${diff.inDays} يوم';
  }

  static String tagLabel(String tag) => switch (tag) {
        'limited_qty' => 'كمية محدودة',
        'weekend_deal' => 'عرض نهاية الأسبوع',
        'app_exclusive' => 'حصري للتطبيق',
        _ => tag,
      };

  static void hapticSuccess() => HapticFeedback.mediumImpact();
  static void hapticTap() => HapticFeedback.selectionClick();
  static void hapticError() => HapticFeedback.heavyImpact();

  static void showSnack(BuildContext context, String message,
      {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? const Color(0xFFD7263D) : const Color(0xFF006C35),
      ),
    );
  }
}
