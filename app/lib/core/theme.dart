import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'design_system.dart';

/// الثيم الكامل — Light و Dark مصممان بعناية (Dark ليس عكس ألوان).
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final Color bg =
        isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final Color surface =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final Color surface2 =
        isDark ? AppColors.darkSurface2 : AppColors.lightSurface2;
    final Color ink = isDark ? AppColors.darkInk : AppColors.lightInk;
    final Color ink2 =
        isDark ? AppColors.darkInkSecondary : AppColors.lightInkSecondary;
    final Color ink3 =
        isDark ? AppColors.darkInkTertiary : AppColors.lightInkTertiary;
    final Color border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final Color shadowColor = isDark ? Colors.black : const Color(0xFF14201A);

    final TextTheme base = GoogleFonts.tajawalTextTheme();
    final TextTheme text = base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
          fontFamily: AppType.displayFamily,
          fontSize: AppType.display,
          fontWeight: AppType.black,
          color: ink),
      headlineLarge: base.headlineLarge?.copyWith(
          fontFamily: AppType.displayFamily,
          fontSize: AppType.titleLarge,
          fontWeight: AppType.bold,
          color: ink),
      headlineMedium: base.headlineMedium?.copyWith(
          fontFamily: AppType.displayFamily,
          fontSize: AppType.title,
          fontWeight: AppType.bold,
          color: ink),
      titleLarge: base.titleLarge?.copyWith(
          fontSize: AppType.subtitle, fontWeight: AppType.semibold, color: ink),
      titleMedium: base.titleMedium?.copyWith(
          fontSize: AppType.body, fontWeight: AppType.semibold, color: ink),
      bodyLarge: base.bodyLarge?.copyWith(
          fontSize: AppType.subtitle, fontWeight: AppType.regular, color: ink),
      bodyMedium: base.bodyMedium?.copyWith(
          fontSize: AppType.body, fontWeight: AppType.regular, color: ink),
      bodySmall: base.bodySmall?.copyWith(
          fontSize: AppType.caption, fontWeight: AppType.regular, color: ink2),
      labelLarge: base.labelLarge?.copyWith(
          fontSize: AppType.body, fontWeight: AppType.semibold, color: ink),
      labelSmall: base.labelSmall?.copyWith(
          fontSize: AppType.overline,
          fontWeight: AppType.bold,
          color: ink3,
          letterSpacing: 0.4),
    );

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: AppColors.gold,
      onSecondary: const Color(0xFF14201A),
      tertiary: AppColors.tealAccent,
      error: AppColors.ruby,
      onError: Colors.white,
      surface: surface,
      onSurface: ink,
      surfaceContainerHighest: surface2,
      outline: border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      textTheme: text,
      fontFamily: AppType.family,
      dividerColor: border,
      shadowColor: shadowColor,
      appBarTheme: AppBarThemeData(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
            fontFamily: AppType.displayFamily,
            fontSize: 18,
            fontWeight: AppType.bold,
            color: ink),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.rLg,
          side: BorderSide(color: border),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.emerald,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md)),
          textStyle: const TextStyle(
              fontFamily: AppType.family,
              fontSize: 15,
              fontWeight: AppType.semibold),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.emerald,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: border, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.emeraldLight),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface2,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.ruby),
        ),
        hintStyle: TextStyle(color: ink3, fontSize: 14),
        labelStyle: TextStyle(color: ink2, fontSize: 14),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface2,
        selectedColor: AppColors.emerald,
        labelStyle:
            TextStyle(color: ink, fontSize: 13, fontWeight: AppType.medium),
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: AppColors.emerald,
        unselectedItemColor: ink3,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        selectedLabelStyle:
            const TextStyle(fontSize: 11, fontWeight: AppType.semibold),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        elevation: 12,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.rLg),
        elevation: 12,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? AppColors.darkSurface2 : const Color(0xFF14201A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : ink3),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? AppColors.emerald : border),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.emerald,
        inactiveTrackColor: border,
        thumbColor: AppColors.gold,
        overlayColor: AppColors.gold.withValues(alpha: 0.15),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.emerald),
    );
  }
}
