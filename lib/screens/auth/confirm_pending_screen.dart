import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/brand_mark.dart';

/// "A member has no profile row until they confirm and sign in for the
/// first time" (§1) — this screen is the honest waiting room for that,
/// rather than pretending sign-up finished.
class ConfirmPendingScreen extends StatelessWidget {
  const ConfirmPendingScreen({super.key, this.email});

  final String? email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              const Center(child: BrandMark(size: 64)),
              const SizedBox(height: AppDimens.space6),
              Text('Check your email', style: AppTextStyles.displayMedium(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space3),
              Text(
                email == null
                    ? "We've sent a confirmation link to your email. Tap it, then come back and sign in."
                    : "We've sent a confirmation link to $email. Tap it, then come back and sign in.",
                style: AppTextStyles.body(color: AppColors.muted),
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              PrimaryButton(label: "I've confirmed — sign in", onPressed: () => context.go('/sign-in')),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}
