import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/app_button.dart';

/// Shown right after the 7th Spotlight question, matching
/// "10-spotlight-welcome". The copy ("Your Match Spotlight is saved")
/// reads as if the account already exists, but per §1 of the integration
/// guide nothing is persisted before sign-up — no profile row exists
/// until the member confirms their email and signs in for the first
/// time. So both "Add my photo" and "Skip for now" lead into account
/// creation (/sign-up), where the answers collected in
/// [QuestionnaireStore] are finally sent as Supabase user metadata. This
/// is a deliberate, documented reconciliation between the design and the
/// backend's actual persistence rules — see BACKEND_INTEGRATION.md.
class SpotlightWelcomeScreen extends StatelessWidget {
  const SpotlightWelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final name = QuestionnaireStore.answers['name'] as String?;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space2),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(
                  value: 1,
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
              const Spacer(),
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.5)),
                  child: const Icon(Icons.check, color: AppColors.lime, size: 42),
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Center(child: Text('SPOTLIGHT COMPLETE', style: AppTextStyles.label(color: AppColors.lime))),
              const SizedBox(height: AppDimens.space2),
              Center(
                child: Text(
                  name == null || name.isEmpty ? 'Welcome.' : 'Welcome,\n$name.',
                  style: AppTextStyles.displayMedium(),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              Center(
                child: Text(
                  "Your Match Spotlight is saved. We're preparing your first curated introductions now.",
                  style: AppTextStyles.secondary(),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              const _ChecklistRow(title: 'Add your photo', subtitle: 'Profiles with a photo get 4x more connections'),
              const SizedBox(height: AppDimens.space3),
              const _ChecklistRow(title: '3 matches waiting', subtitle: 'Your first curated deck opens today'),
              const SizedBox(height: AppDimens.space3),
              const _ChecklistRow(title: 'Finish your profile', subtitle: 'Values, interests and story — two minutes'),
              const Spacer(),
              PrimaryButton(label: 'Add my photo', onPressed: () => context.push('/sign-up')),
              const SizedBox(height: AppDimens.space3),
              Center(
                child: TextButton(
                  onPressed: () => context.push('/sign-up'),
                  child: Text('Skip for now', style: AppTextStyles.secondary()),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppDimens.space4),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.2)),
          ),
          const SizedBox(width: AppDimens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold()),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.secondary()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
