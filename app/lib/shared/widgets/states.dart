import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:deals_community/core/design_system.dart';

/// حالات مصممة: تحميل (shimmer)، فارغ، خطأ، أوفلاين، رفض إذن.
/// كل حالة بأيقونة/رسم ونص عربي واضح وزر فعل حقيقي.

class DealListShimmer extends StatelessWidget {
  const DealListShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark ? AppColors.darkSurface2 : const Color(0xFFEDEAE0),
      highlightColor: isDark ? AppColors.darkSurface : Colors.white,
      child: ListView.separated(
        padding: AppSpacing.pagePadding,
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (_, __) => Container(
          height: 290,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppRadius.rLg,
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.emeraldGradient,
                boxShadow: AppShadows.lifted(
                    isDark ? Colors.black : const Color(0xFF14201A)),
              ),
              child: Icon(icon, size: 44, color: Colors.white),
            ),
            const SizedBox(height: 20),
            Text(title,
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark
                        ? AppColors.darkInkSecondary
                        : AppColors.lightInkSecondary),
                textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
            if (secondaryLabel != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onSecondary,
                child: Text(secondaryLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'حدث خطأ ما',
      subtitle: message,
      actionLabel: 'إعادة المحاولة',
      onAction: onRetry,
    );
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: AppColors.goldDeep,
      child: const Row(
        children: [
          Icon(Icons.wifi_off, size: 16, color: Colors.white),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'وضع عدم الاتصال — تعرض نسخة محفوظة من العروض',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class PermissionDeniedState extends StatelessWidget {
  final VoidCallback onChooseManually;
  final VoidCallback onOpenSettings;
  const PermissionDeniedState({
    super.key,
    required this.onChooseManually,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.location_off_outlined,
      title: 'تم رفض إذن الموقع',
      subtitle:
          'اختر المدينة والحي يدوياً لمتابعة التصفح، أو فعّل الإذن من الإعدادات.',
      actionLabel: 'اختيار المدينة يدوياً',
      onAction: onChooseManually,
      secondaryLabel: 'فتح الإعدادات',
      onSecondary: onOpenSettings,
    );
  }
}
