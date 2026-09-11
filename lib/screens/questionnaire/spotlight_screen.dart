import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

class SpotlightScreen extends StatefulWidget {
  const SpotlightScreen({super.key});

  @override
  State<SpotlightScreen> createState() => _SpotlightScreenState();
}

class _SpotlightScreenState extends State<SpotlightScreen> {
  int _selected = 0;
  static const int step = 4;
  static const int totalSteps = 7;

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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Spotlight', style: AppTextStyles.heading()),
                        Text('Step $step of $totalSteps', style: AppTextStyles.secondary()),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: Text('Save', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: step / totalSteps,
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Text('QUESTION $step', style: AppTextStyles.label(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space2),
              Text('What are you praying towards in the next season?', style: AppTextStyles.displaySmall()),
              const SizedBox(height: AppDimens.space6),
              Expanded(
                child: ListView.separated(
                  itemCount: MockData.questionnaireOptions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                  itemBuilder: (context, i) {
                    final option = MockData.questionnaireOptions[i];
                    final active = i == _selected;
                    return AppCard(
                      active: active,
                      onTap: () => setState(() => _selected = i),
                      child: Row(
                        children: [
                          Icon(
                            active ? Icons.check_circle : Icons.circle_outlined,
                            color: active ? AppColors.lime : AppColors.muted,
                            size: 22,
                          ),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(child: Text(option, style: AppTextStyles.bodyBold())),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Text(
                'Your answers shape the matches we hand-pick for you. Nothing is shown publicly.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space4),
              PrimaryButton(label: 'Continue', onPressed: () => context.go('/home')),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}
