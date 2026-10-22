import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';

/// The recurring card treatment used throughout the app:
/// 3% cream fill + 10% cream hairline border on dark surfaces.
/// Pass [active] to switch to the 10% lime fill / full lime border
/// selected state (used for the checked questionnaire option, the
/// active filter pill's container, etc.)
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.active = false,
    this.padding = const EdgeInsets.all(AppDimens.space4),
    this.onTap,
    this.onLongPress,
    this.margin,
  });

  final Widget child;
  final bool active;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: active ? AppColors.cardFillActive : AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(
          color: active ? AppColors.lime : AppColors.cardBorderDark,
          width: AppDimens.borderWidth,
        ),
      ),
      child: child,
    );

    if (onTap == null && onLongPress == null) return card;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: card,
    );
  }
}

/// Small rounded-square tag, e.g. "Verified", "Within a year", "ID verified".
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.active = false,
    this.foregroundColor,
    this.filled = false,
  });

  final String label;
  final bool active;
  final Color? foregroundColor;

  /// Solid lime fill, e.g. the "All" filter pill when selected.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = foregroundColor ?? (filled ? AppColors.ink : (active ? AppColors.lime : AppColors.cream));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
      decoration: BoxDecoration(
        color: filled ? AppColors.lime : (active ? AppColors.cardFillActive : AppColors.cardFillDark),
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        border: filled
            ? null
            : Border.all(
                color: active ? AppColors.lime : AppColors.cardBorderDark,
                width: AppDimens.borderWidth,
              ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Outfit',
          fontWeight: FontWeight.w700,
          fontSize: 9.5,
          color: fg,
        ),
      ),
    );
  }
}