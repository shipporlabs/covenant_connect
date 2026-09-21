import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';

/// Generic placeholder for Community tiles the integration guide never
/// describes a table or function for ("Ask & Learn", "Daily Wisdom",
/// "Sparks"). Rather than fake data for these, the tile still exists (per
/// the design) but is honest that there's no backend surface for it yet
/// — same spirit as the guide's own "request as a ticket" language for
/// endpoints that aren't exposed.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.description});

  final String title;
  final String description;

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
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                  ),
                  Text(title, style: AppTextStyles.heading()),
                ],
              ),
              const Spacer(),
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.hourglass_empty, color: AppColors.muted, size: 36),
                    const SizedBox(height: AppDimens.space4),
                    Text('Coming soon', style: AppTextStyles.displaySmall(), textAlign: TextAlign.center),
                    const SizedBox(height: AppDimens.space2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space6),
                      child: Text(description, style: AppTextStyles.secondary(), textAlign: TextAlign.center),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}
