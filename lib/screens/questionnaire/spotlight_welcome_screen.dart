import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/onboarding_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/app_button.dart';

/// Screen 13 "Spotlight complete / Welcome, Grace." — now shown after the
/// member's first sign-in (Create account → Check your inbox → Sign in →
/// here), when they finally have a profile.
///
/// On open it writes the Spotlight answers to that profile
/// ([OnboardingRepository.syncPendingSpotlight]); if that can't finish
/// now, the answers stay on the device and are retried on the next app
/// start. "Add my photo" opens Photos (72), which works because the
/// member is signed in; "Skip for now" goes Home.
class SpotlightWelcomeScreen extends StatefulWidget {
  const SpotlightWelcomeScreen({super.key});

  @override
  State<SpotlightWelcomeScreen> createState() => _SpotlightWelcomeScreenState();
}

class _SpotlightWelcomeScreenState extends State<SpotlightWelcomeScreen> {
  // Read before syncing, which clears the answers.
  final String? _name = QuestionnaireStore.name;
  bool _saving = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    final ok = await OnboardingRepository().syncPendingSpotlight();
    if (mounted) {
      setState(() {
        _saving = false;
        _saved = ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _name;
    // Back shouldn't drop the member into the questions again.
    return PopScope(
      canPop: false,
      child: Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            children: [
              const SizedBox(height: AppDimens.space6),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: 1,
                  minHeight: 3,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: AppDimens.space10),
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.5)),
                        child: const Icon(Icons.check, color: AppColors.lime, size: 60),
                      ),
                      const SizedBox(height: AppDimens.space8),
                      Text('SPOTLIGHT COMPLETE', style: AppTextStyles.label(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space4),
                      Text(
                        name == null ? 'Welcome.' : 'Welcome,\n$name.',
                        style: AppTextStyles.displayMedium().copyWith(fontSize: 34, height: 1.1),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimens.space4),
                      Text(
                        _saving
                            ? 'Saving your Match Spotlight…'
                            : _saved
                                ? "Your Match Spotlight is saved. We're preparing your first curated introductions now."
                                : "We're preparing your first curated introductions now. Your answers will finish saving in the background.",
                        style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14, height: 1.6),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimens.space6),
                      const _ChecklistRow(title: 'Add your photo', subtitle: 'Profiles with a photo get 4x more connections'),
                      const SizedBox(height: AppDimens.space3),
                      const _ChecklistRow(title: '3 matches waiting', subtitle: 'Your first curated deck opens today'),
                      const SizedBox(height: AppDimens.space3),
                      const _ChecklistRow(title: 'Finish your profile', subtitle: 'Values, interests and story — two minutes'),
                      const SizedBox(height: AppDimens.space6),
                    ],
                  ),
                ),
              ),
              PrimaryButton(
                label: 'ADD MY PHOTO',
                onPressed: _saving ? null : () => context.go('/profile/settings/photos'),
              ),
              const SizedBox(height: AppDimens.space3),
              TextButton(
                onPressed: _saving ? null : () => context.go('/home'),
                child: Text('Skip for now', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15)),
              ),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space5, vertical: AppDimens.space4),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.2)),
          ),
          const SizedBox(width: AppDimens.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.body().copyWith(fontSize: 15)),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.secondary().copyWith(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
