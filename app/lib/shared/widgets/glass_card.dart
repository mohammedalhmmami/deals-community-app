import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';

/// بطاقة زجاجية موحّدة — سطح شفاف مع حدود ناعمة وظل خفيف.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? tint;
  const GlassCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.radius = AppRadius.lg,
    this.onTap,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glass = tint ?? (isDark ? AppColors.darkGlass : AppColors.lightGlass);
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: glass,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: border),
            boxShadow: AppShadows.soft(
                isDark ? Colors.black : const Color(0xFF14201A)),
          ),
          child: child,
        ),
      ),
    );
    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: card,
    );
  }
}

/// زر ذهبي متدرج موحّد.
class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  const GoldButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: onPressed == null ? null : AppColors.goldGradient,
        color: onPressed == null ? Colors.grey : null,
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: onPressed == null ? null : AppShadows.glowGold,
      ),
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: const Color(0xFF14201A),
          disabledForegroundColor: Colors.white70,
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18),
                    const SizedBox(width: 8),
                  ],
                  Text(label),
                ],
              ),
      ),
    );
  }
}

/// شارة خصم متدرجة (حمراء/برتقالية) مع ظل.
class DiscountBadge extends StatelessWidget {
  final int percent;
  final bool large;
  const DiscountBadge({super.key, required this.percent, this.large = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 10,
        vertical: large ? 7 : 5,
      ),
      decoration: BoxDecoration(
        gradient: AppColors.discountGradient,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: [
          BoxShadow(
            color: AppColors.ruby.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text(
        'خصم $percent%',
        style: TextStyle(
          color: Colors.white,
          fontSize: large ? 15 : 12,
          fontWeight: AppType.bold,
        ),
      ),
    );
  }
}

/// شارة موثّق (علامة صح ذهبية/خضراء).
class VerifiedBadge extends StatelessWidget {
  final double size;
  const VerifiedBadge({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(1),
      decoration: const BoxDecoration(
        gradient: AppColors.goldGradient,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.verified, size: size, color: Colors.white),
    );
  }
}
