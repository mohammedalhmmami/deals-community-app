import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';
import 'package:deals_community/core/models.dart';

/// شريحة تصنيف — دائرية، بلون التصنيف عند التحديد، مع أيقونة.
class CategoryChip extends StatelessWidget {
  final Category? category; // null = "الكل"
  final bool selected;
  final VoidCallback onTap;
  const CategoryChip({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  static IconData iconFor(String name) => switch (name) {
        'restaurant' || 'local_dining' => Icons.restaurant_outlined,
        'phone_iphone' || 'devices' => Icons.devices_outlined,
        'spa' || 'perfume' => Icons.spa_outlined,
        'checkroom' || 'fashion' => Icons.checkroom_outlined,
        'directions_car' || 'automotive' => Icons.directions_car_outlined,
        'flight' || 'travel' => Icons.flight_outlined,
        'shopping_cart' || 'supermarket' => Icons.shopping_cart_outlined,
        'home' => Icons.home_outlined,
        _ => Icons.local_offer_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = category == null ? 'الكل' : category!.nameAr;
    final icon = category == null
        ? Icons.grid_view_rounded
        : iconFor(category!.iconName);
    final color = category == null
        ? AppColors.emerald
        : AppColors.categoryColor(category!.id);
    final bg = selected
        ? color
        : (isDark ? AppColors.darkSurface2 : AppColors.lightSurface2);
    final fg = selected
        ? Colors.white
        : (isDark ? AppColors.darkInk : AppColors.lightInk);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected
                ? color
                : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 13, fontWeight: AppType.semibold, color: fg)),
          ],
        ),
      ),
    );
  }
}

/// عنوان قسم مع رابط "عرض الكل".
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            gradient: AppColors.goldGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        const Spacer(),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(actionLabel!),
                const Icon(Icons.arrow_back_ios_new, size: 13),
              ],
            ),
          ),
      ],
    );
  }
}

/// ── التصميم 8 (معدّل): أيقونات تصنيفات متوسطة ──────────────────────────
/// شبكة متوازنة: أيقونة 56–64dp ملوّنة بلون التصنيف المميز مع تسمية
/// تحتها، وباقي المساحة لبطاقات العروض. تُستخدم في الرئيسية والبحث.
class CategoryIconGrid extends StatelessWidget {
  final List<Category> categories;
  final String? selectedId; // null = الكل
  final ValueChanged<String?> onSelect;
  const CategoryIconGrid({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final items = <Category?>[null, ...categories];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 8,
        childAspectRatio: 0.92,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final c = items[i];
        final selected = selectedId == c?.id;
        final color =
            c == null ? AppColors.emerald : AppColors.categoryColor(c.id);
        final icon = c == null
            ? Icons.grid_view_rounded
            : CategoryChip.iconFor(c.iconName);
        final label = c == null ? 'الكل' : c.nameAr;
        return InkWell(
          onTap: () => onSelect(c?.id),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: selected
                      ? color
                      : color.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? color : color.withValues(alpha: 0.35),
                    width: selected ? 2 : 1,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: selected ? Colors.white : color,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? AppType.bold : AppType.medium,
                  color: selected
                      ? color
                      : (isDark ? AppColors.darkInk : AppColors.lightInk),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }
}
