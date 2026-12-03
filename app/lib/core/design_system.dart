import 'package:flutter/material.dart';

/// Design System — مجتمع التخفيضات والعروض الذكي
///
/// لوحة عصرية مميزة: ذهبي + زمردي داكن على أسطح زجاجية.
/// مقاسات موحّدة بمضاعفات 4/8/12/16، نصف قطر موحّد، ظلال ناعمة،
/// خط Tajawal/Cairo بأوزان واضحة. Dark Mode مصمم بعناية وليس عكس ألوان.
abstract final class AppColors {
  // ── Brand ──────────────────────────────────────────────────────────────
  static const Color gold = Color(0xFFC9A227); // ذهبي أساسي
  static const Color goldLight = Color(0xFFE8C766);
  static const Color goldDeep = Color(0xFF9A7B14);
  static const Color goldSoft = Color(0xFFFFF6DB);

  static const Color emerald = Color(0xFF006C35); // أخضر سعودي
  static const Color emeraldLight = Color(0xFF00A651);
  static const Color emeraldDeep = Color(0xFF004D26);
  static const Color emeraldSoft = Color(0xFFE3F5EC);

  static const Color tealAccent = Color(0xFF0FA3A3);
  static const Color coral = Color(0xFFE4572E); // خصم / تنبيه
  static const Color ruby = Color(0xFFD7263D);

  // ── Light theme surfaces ───────────────────────────────────────────────
  static const Color lightBackground = Color(0xFFF6F4EE);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFF1EEE6);
  static const Color lightInk = Color(0xFF14201A);
  static const Color lightInkSecondary = Color(0xFF5B6B62);
  static const Color lightInkTertiary = Color(0xFF8A978F);
  static const Color lightBorder = Color(0xFFE4DFD2);
  static const Color lightGlass = Color(0xB3FFFFFF);

  // ── Dark theme surfaces (مصممة بعناية: زمردي داكن عميق، لا أسود صريح) ──
  static const Color darkBackground = Color(0xFF0B1712);
  static const Color darkSurface = Color(0xFF122019);
  static const Color darkSurface2 = Color(0xFF1A2C23);
  static const Color darkInk = Color(0xFFF2EFE6);
  static const Color darkInkSecondary = Color(0xFFB7C2B8);
  static const Color darkInkTertiary = Color(0xFF7E8F84);
  static const Color darkBorder = Color(0xFF26382D);
  static const Color darkGlass = Color(0xB3122019);

  // ── Category palette ───────────────────────────────────────────────────
  static const Map<String, Color> categoryColors = {
    'restaurants': Color(0xFFE4572E),
    'electronics': Color(0xFF2563EB),
    'perfumes': Color(0xFFC026D3),
    'fashion': Color(0xFFDB2777),
    'automotive': Color(0xFF475569),
    'travel': Color(0xFF0EA5E9),
    'supermarkets': Color(0xFF16A34A),
    'home': Color(0xFFD97706),
  };

  static Color categoryColor(String key) => categoryColors[key] ?? emeraldLight;

  // ── Gradients ──────────────────────────────────────────────────────────
  static const LinearGradient goldGradient = LinearGradient(
    colors: [Color(0xFFE8C766), Color(0xFFC9A227), Color(0xFF9A7B14)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient emeraldGradient = LinearGradient(
    colors: [Color(0xFF00A651), Color(0xFF006C35), Color(0xFF004D26)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient discountGradient = LinearGradient(
    colors: [Color(0xFFFF7A45), Color(0xFFD7263D)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF0B1712), Color(0xFF006C35)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

/// مقاسات وتباعد موحّدة (مضاعفات 4/8/12/16).
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  static const EdgeInsets pagePadding =
      EdgeInsets.symmetric(horizontal: md, vertical: sm);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
}

/// نصف قطر موحّد.
abstract final class AppRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double pill = 999;

  static const BorderRadius rSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius rMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius rLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius rXl = BorderRadius.all(Radius.circular(xl));
}

/// ظلال ناعمة موحّدة.
abstract final class AppShadows {
  static List<BoxShadow> soft(Color shadowColor) => [
        BoxShadow(
          color: shadowColor.withValues(alpha: 0.08),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
  static List<BoxShadow> lifted(Color shadowColor) => [
        BoxShadow(
          color: shadowColor.withValues(alpha: 0.12),
          blurRadius: 24,
          offset: const Offset(0, 12),
        ),
      ];
  static List<BoxShadow> glowGold = [
    BoxShadow(
      color: AppColors.gold.withValues(alpha: 0.35),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

/// أوزان الخط (Tajawal/Cairo عبر Google Fonts).
abstract final class AppType {
  static const String family = 'Tajawal';
  static const String displayFamily = 'Cairo';

  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w700;
  static const FontWeight bold = FontWeight.w800;
  static const FontWeight black = FontWeight.w900;

  static const double display = 32;
  static const double titleLarge = 24;
  static const double title = 20;
  static const double subtitle = 16;
  static const double body = 14;
  static const double caption = 12;
  static const double overline = 11;
}
