import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.obscureText = false,
    this.keyboardType,
  });

  final String label;
  final TextEditingController? controller;
  final bool obscureText;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.cream)),
        const SizedBox(height: AppDimens.space2),
        TextField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          style: AppTextStyles.body(),
          cursorColor: AppColors.lime,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.cardFillDark,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppDimens.space4,
              vertical: AppDimens.space4,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              borderSide: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              borderSide: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              borderSide: const BorderSide(color: AppColors.lime, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }
}
