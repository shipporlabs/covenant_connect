import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/brand_mark.dart';

/// Welcome — design screen 03: lime top half with the black knot, cream
/// lower half with the black wordmark, a short lime rule, the line about
/// praying about marriage, and the two buttons.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lightBackground,
      body: Column(
        children: [
          Expanded(
            flex: 42,
            child: Container(
              width: double.infinity,
              color: AppColors.lime,
              child: const SafeArea(
                bottom: false,
                child: Center(child: BrandMark(size: 130, color: AppColors.lightForeground)),
              ),
            ),
          ),
          Expanded(
            flex: 58,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.space8, AppDimens.space8, AppDimens.space8, AppDimens.space6),
                child: Column(
                  children: [
                    const BrandWordmark(width: 200, color: AppColors.lightForeground),
                    const SizedBox(height: AppDimens.space6),
                    Container(width: 60, height: 1.5, color: AppColors.lime),
                    const SizedBox(height: AppDimens.space5),
                    Text(
                      'A Christian dating community for people who are praying about marriage, not playing at dating.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body(color: AppColors.lightForeground.withOpacity(0.7)).copyWith(fontSize: 14, height: 1.5),
                    ),
                    const Spacer(),
                    _DarkButton(label: 'Start my journey', onPressed: () => context.push('/questionnaire')),
                    const SizedBox(height: AppDimens.space3),
                    SecondaryButton(
                      label: 'I already have an account',
                      foregroundColor: AppColors.lightForeground,
                      borderColor: AppColors.lightForeground.withOpacity(0.35),
                      onPressed: () => context.push('/sign-in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Black button with lime text, as on screen 03.
class _DarkButton extends StatelessWidget {
  const _DarkButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lightForeground,
          foregroundColor: AppColors.lime,
          elevation: 0,
          shape: const RoundedRectangleBorder(),
        ),
        child: Text(label, style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 15)),
      ),
    );
  }
}
