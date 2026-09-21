import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

enum _StepType { text, choice }

class _Step {
  const _Step({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.type,
    this.options = const [],
    this.hint,
  });

  final String key;
  final String title;
  final String subtitle;
  final _StepType type;
  final List<String> options;
  final String? hint;
}

/// The full 7-step Match Spotlight questionnaire.
///
/// Only steps 5, 6 and 7 ("Where do you worship?", "What are you here
/// for?", "If God leads, when would you hope to marry?") had supplied
/// designs — those three match the screenshots exactly, including their
/// copy and option lists. Steps 1-4 (name, gender, age bracket, location)
/// had no design reference, so they're built in the same visual language
/// (label → Gloock headline → subtitle → options/field → Continue) as an
/// inferred best guess, flagged here and in BACKEND_INTEGRATION.md.
///
/// Every answer is only ever held in [QuestionnaireStore] — per §1 of the
/// integration guide, nothing here is written anywhere until it rides
/// along as Supabase user metadata on sign-up.
class SpotlightScreen extends StatefulWidget {
  const SpotlightScreen({super.key});

  @override
  State<SpotlightScreen> createState() => _SpotlightScreenState();
}

class _SpotlightScreenState extends State<SpotlightScreen> {
  static final List<_Step> _steps = [
    const _Step(
      key: 'name',
      title: "What's your name?",
      subtitle: "So your matches know who they're praying about.",
      type: _StepType.text,
      hint: 'First name',
    ),
    const _Step(
      key: 'gender',
      title: 'Are you a man or a woman?',
      subtitle: 'This helps us match you the right way round.',
      type: _StepType.choice,
      options: MockData.genderOptions,
    ),
    const _Step(
      key: 'age_bracket',
      title: 'How old are you?',
      subtitle: 'A range is enough for now.',
      type: _StepType.choice,
      options: MockData.ageBracketOptions,
    ),
    const _Step(
      key: 'location',
      title: 'Where are you based?',
      subtitle: 'City is fine — this helps us find matches nearby.',
      type: _StepType.text,
      hint: 'City, country',
    ),
    const _Step(
      key: 'denomination',
      title: 'Where do you worship?',
      subtitle: 'Your church expression, so we can honour your tradition.',
      type: _StepType.choice,
      options: MockData.denominationOptions,
    ),
    const _Step(
      key: 'goal',
      title: 'What are you here for?',
      subtitle: 'Covenant Connect is built for people pursuing marriage.',
      type: _StepType.choice,
      options: MockData.questionnaireGoalOptions,
    ),
    const _Step(
      key: 'timeline_goal',
      title: 'If God leads, when would you hope to marry?',
      subtitle: '',
      type: _StepType.choice,
      options: MockData.questionnaireOptions,
    ),
  ];

  int _stepIndex = 0;
  int _selectedOption = 0;
  final _textController = TextEditingController();

  _Step get _step => _steps[_stepIndex];

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _restoreStepState() {
    final saved = QuestionnaireStore.answers[_step.key];
    if (_step.type == _StepType.text) {
      _textController.text = saved is String ? saved : '';
    } else {
      _selectedOption = saved is String ? _step.options.indexOf(saved).clamp(0, _step.options.length - 1) : 0;
    }
  }

  void _continue() {
    if (_step.type == _StepType.text) {
      final value = _textController.text.trim();
      if (value.isEmpty) return;
      QuestionnaireStore.setAnswer(_step.key, value);
    } else {
      QuestionnaireStore.setAnswer(_step.key, _step.options[_selectedOption]);
    }

    if (_stepIndex == _steps.length - 1) {
      context.push('/questionnaire/welcome');
      return;
    }

    setState(() {
      _stepIndex++;
      _restoreStepState();
    });
  }

  void _back() {
    if (_stepIndex == 0) {
      context.pop();
      return;
    }
    setState(() {
      _stepIndex--;
      _restoreStepState();
    });
  }

  @override
  Widget build(BuildContext context) {
    final step = _step;
    final totalSteps = _steps.length;
    final canContinue = step.type == _StepType.text ? true : step.options.isNotEmpty;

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
                    onPressed: _back,
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                  ),
                  const Spacer(),
                  Text('Step ${_stepIndex + 1} of $totalSteps', style: AppTextStyles.secondary()),
                ],
              ),
              const SizedBox(height: AppDimens.space2),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (_stepIndex + 1) / totalSteps,
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Text('MATCH SPOTLIGHT', style: AppTextStyles.label(color: AppColors.lime)),
              const SizedBox(height: AppDimens.space2),
              Text(step.title, style: AppTextStyles.displaySmall()),
              if (step.subtitle.isNotEmpty) ...[
                const SizedBox(height: AppDimens.space3),
                Text(step.subtitle, style: AppTextStyles.secondary()),
              ],
              const SizedBox(height: AppDimens.space6),
              Expanded(
                child: step.type == _StepType.text
                    ? _TextStep(controller: _textController, hint: step.hint ?? '', onSubmitted: (_) => _continue())
                    : ListView.separated(
                        itemCount: step.options.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                        itemBuilder: (context, i) {
                          final active = i == _selectedOption;
                          return AppCard(
                            active: active,
                            onTap: () => setState(() => _selectedOption = i),
                            child: Row(
                              children: [
                                Expanded(child: Text(step.options[i], style: AppTextStyles.bodyBold())),
                                Icon(
                                  active ? Icons.radio_button_checked : Icons.radio_button_off,
                                  color: active ? AppColors.lime : AppColors.muted,
                                  size: 20,
                                ),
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
              PrimaryButton(label: 'Continue', onPressed: canContinue ? _continue : null),
              const SizedBox(height: AppDimens.space2),
              Center(child: Text('Takes under two minutes', style: AppTextStyles.secondary())),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextStep extends StatelessWidget {
  const _TextStep({required this.controller, required this.hint, required this.onSubmitted});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space2),
        decoration: BoxDecoration(
          color: AppColors.cardFillDark,
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
        ),
        child: TextField(
          controller: controller,
          autofocus: true,
          style: AppTextStyles.displaySmall().copyWith(fontSize: 16),
          cursorColor: AppColors.lime,
          textInputAction: TextInputAction.done,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTextStyles.secondary(),
            border: InputBorder.none,
            isDense: true,
          ),
        ),
      ),
    );
  }
}
