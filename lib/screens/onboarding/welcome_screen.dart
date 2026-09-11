import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lightBackground,
      body: Column(
        children: [
          // Lime hero panel with the mark.
          Expanded(
            flex: 5,
            child: Container(
              width: double.infinity,
              color: AppColors.lime,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: Icon(Icons.diamond_outlined, size: 90, color: AppColors.lightForeground),
                ),
              ),
            ),
          ),
          // Cream content panel.
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              color: AppColors.lightBackground,
              padding: const EdgeInsets.fromLTRB(
                AppDimens.pageMargin,
                AppDimens.space6,
                AppDimens.pageMargin,
                AppDimens.space6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('COVENANT', style: _titleStyle(context)),
                  Text('CONNECT', style: _titleStyle(context).copyWith(color: AppColors.deepLime)),
                  const SizedBox(height: AppDimens.space4),
                  Text(
                    'A Christian dating platform for people who are praying about marriage, not playing at dating.',
                    style: AppTextStyles.body(color: AppColors.lightForeground.withOpacity(0.75)),
                  ),
                  const Spacer(),
                  PrimaryButton(
                    label: 'Start my journey',
                    onPressed: () => context.push('/questionnaire'),
                  ),
                  const SizedBox(height: AppDimens.space3),
                  SecondaryButton(
                    label: 'I already have an account',
                    foregroundColor: AppColors.lightForeground,
                    borderColor: AppColors.lightForeground.withOpacity(0.25),
                    onPressed: () => context.push('/sign-in'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _titleStyle(BuildContext context) => AppTextStyles.displayMedium(color: AppColors.lightForeground).copyWith(fontSize: 28);
}
