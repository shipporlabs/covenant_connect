import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

/// Lime fill, ink text, 44dp tall (120–130px design height), 3dp corner
/// radius — square, not pill-shaped.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.trailingIcon,
    this.fullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? trailingIcon;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final child = ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.lime,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: AppColors.lime.withOpacity(0.4),
        minimumSize: Size(fullWidth ? double.infinity : 0, AppDimens.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
        elevation: 0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppTextStyles.bodyBold(color: AppColors.ink)),
          if (trailingIcon != null) ...[
            const SizedBox(width: AppDimens.space2),
            Icon(trailingIcon, size: 18, color: AppColors.ink),
          ],
        ],
      ),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: child) : child;
  }
}

/// Transparent fill, 25% cream border — used for lower-priority actions
/// ("Save", "I already have an account").
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.foregroundColor = AppColors.cream,
    this.borderColor,
    this.fullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color foregroundColor;
  final Color? borderColor;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final child = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: foregroundColor,
        side: BorderSide(color: borderColor ?? AppColors.secondaryButtonBorder, width: 1),
        minimumSize: Size(fullWidth ? double.infinity : 0, AppDimens.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
      ),
      child: Text(label, style: AppTextStyles.bodyBold(color: foregroundColor)),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: child) : child;
  }
}
